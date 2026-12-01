-- Regras de prisão: executar este arquivo uma vez no Supabase SQL Editor
-- Fiança igual ao salário configurado na sala (R$ 1.000, R$ 2.000 ou R$ 3.000) ou cumprir 3 rodadas completas na prisão.
-- As funções são CREATE OR REPLACE e podem ser reaplicadas com segurança.

CREATE OR REPLACE FUNCTION roll_dice(p_code TEXT, p_player_id UUID)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_player RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_cur_player RECORD;
    v_die1 INT;
    v_die2 INT;
    v_total INT;
    v_is_double BOOLEAN;
    v_doubles_count INT;
    v_go_to_jail BOOLEAN := FALSE;
    v_new_pos INT;
    v_old_pos INT;
    v_passed_go BOOLEAN := FALSE;
    v_salary INT;
    v_square RECORD;
    v_owner_id TEXT;
    v_rent INT;
    v_card RECORD;
    v_card_effect JSONB;
    v_patch JSONB := '{"pl":{}}';
    v_lg JSONB := '[]';
    v_ph TEXT := 'roll';
    v_ev_n BIGINT;
    v_new_t INT;
    v_alive_count INT;
    v_winner TEXT;
    v_pl JSONB;
    v_ord JSONB;
    v_cfg JSONB;
    v_ow JSONB := '{}';
    v_rt JSONB := '{}';
    v_iv JSONB := '{}';
    v_cash JSONB := '{}';
    v_due TEXT;
    v_new_money INT;
    v_key TEXT;
    i INT;
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    -- Lock room e validar
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl');
    v_ow := COALESCE(v_data->'ow', '{}'::jsonb);
    v_rt := COALESCE(v_data->'rt', '{}'::jsonb);
    v_iv := COALESCE(v_data->'iv', '{}'::jsonb);
    v_cfg := v_data->'cfg';
    v_salary := (v_cfg->>'salary')::int;
    v_pl := v_data->'pl';
    v_ord := v_data->'ord';
    v_ev_n := (v_data->'ev'->>'n')::bigint + 1;

    -- Validar vez
    v_cur_pid := v_ord->>(v_data->>'t')::int;
    IF v_cur_pid IS NULL THEN RAISE EXCEPTION 'no_current_player' USING ERRCODE = 'P0013'; END IF;

    -- Verificar se o player_id é o da vez ou um local dele
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    IF v_data->>'ph' <> 'roll' THEN RAISE EXCEPTION 'invalid_phase' USING ERRCODE = 'P0014'; END IF;

    SELECT
        v_data->'pl'->v_cur_pid->>'n' AS name,
        COALESCE((v_data->'pl'->v_cur_pid->>'a')::integer, 1) = 0 AS is_bankrupt,
        COALESCE((v_data->'pl'->v_cur_pid->>'in_jail')::boolean, FALSE)
            OR COALESCE((v_data->'pl'->v_cur_pid->>'sk')::integer, 0) > 0 AS in_jail
    INTO v_cur_player;
    IF v_cur_player.is_bankrupt THEN RAISE EXCEPTION 'player_bankrupt' USING ERRCODE = 'P0012'; END IF;

    -- Prisão: cada vez do jogador conta como uma rodada cumprida.
    -- Na terceira rodada ele é liberado automaticamente; não se movimenta nesse turno.
    IF v_cur_player.in_jail THEN
        DECLARE
            v_jail_turns INT;
        BEGIN
            v_jail_turns := COALESCE((v_data->'pl'->v_cur_pid->>'jail_turns')::int, 0) + 1;
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], to_jsonb(v_jail_turns));
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
            IF v_jail_turns >= 3 THEN
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'false');
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' cumpriu 3 rodadas e saiu da Prisão.');
            ELSE
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' continua preso (' || v_jail_turns || '/3 rodadas).');
            END IF;
        END;
        v_ph := 'roll';
        v_doubles_count := 0;
        v_die1 := (v_data->'ev'->>'a')::int;
        v_die2 := (v_data->'ev'->>'b')::int;
        v_total := v_die1 + v_die2;
        v_is_double := FALSE;
        v_go_to_jail := FALSE;
    ELSE
        -- Rolar dados no servidor
        v_die1 := floor(random() * 6) + 1;
        v_die2 := floor(random() * 6) + 1;
        v_total := v_die1 + v_die2;
        v_is_double := (v_die1 = v_die2);

        v_doubles_count := COALESCE((v_data->'ev'->>'doubles_count')::int, 0);
        IF v_is_double THEN
            v_doubles_count := v_doubles_count + 1;
        ELSE
            v_doubles_count := 0;
        END IF;

        -- 3 dobrados = prisão
        v_go_to_jail := (v_doubles_count >= 3);

        v_lg := v_lg || to_jsonb(v_cur_player.name || ' tirou ' || v_total || CASE WHEN v_is_double THEN ' (DOBRADOS!)' ELSE '' END);

        IF v_go_to_jail THEN
            -- Vai para prisão
            v_new_pos := 10;
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'p'], '10');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'true');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');

            v_lg := v_lg || to_jsonb(v_cur_player.name || ' tirou 3 dobrados seguidos! Vai para a Prisão.');
            v_ph := 'roll'; -- próximo jogador
        ELSE
            -- Movimento normal
            v_old_pos := (v_pl->v_cur_pid->>'p')::int;
            v_new_pos := (v_old_pos + v_total) % 40;
            v_passed_go := (v_old_pos + v_total >= 40);

            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'p'], to_jsonb(v_new_pos));

            IF v_passed_go THEN
                v_new_money := (v_pl->v_cur_pid->>'m')::int + v_salary;
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_new_money));
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' passou pelo Início: +' || v_salary);
            END IF;

            -- Processar casa
            SELECT * INTO v_square FROM board_squares WHERE position = v_new_pos;

            -- Propriedade comprável (P, T, U)
            IF v_square.type IN ('property', 'estacao', 'companhia') THEN
                v_owner_id := NULL;
                IF v_data->'ow' ? v_new_pos::text THEN
                    v_owner_id := NULLIF(v_data->'ow'->>v_new_pos::text, '');
                END IF;

                IF v_owner_id IS NULL OR NOT COALESCE((v_pl->v_owner_id->>'a')::boolean, FALSE) THEN
                    -- Disponível para compra
                    v_ph := 'buy';
                ELSIF v_owner_id <> v_cur_pid THEN
                    -- Pagar aluguel
                    v_rent := _calculate_rent(v_data, v_new_pos);
                    v_new_money := (v_pl->v_cur_pid->>'m')::int - v_rent;
                    IF v_new_money < 0 THEN
                        -- Falência será tratada abaixo
                    END IF;
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_new_money));
                    v_cash := v_cash || jsonb_build_object(v_owner_id::text, COALESCE((v_pl->v_owner_id->>'m')::int, 0) + v_rent);
                    v_lg := v_lg || to_jsonb(v_cur_player.name || ' pagou ' || v_rent || ' de aluguel a ' || (v_pl->v_owner_id->>'n') || ' (' || v_square.name || ')');
                    v_due := v_owner_id;
                ELSE
                    v_lg := v_lg || to_jsonb(v_cur_player.name || ' parou em um imóvel próprio.');
                END IF;

            -- Imposto/Taxa (X)
            ELSIF v_square.type = 'tax' THEN
                v_new_money := (v_pl->v_cur_pid->>'m')::int - v_square.price;
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_new_money));
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' pagou ' || v_square.price || ' de ' || v_square.name);

            -- Prisão (G - Vá para a Prisão)
            ELSIF v_square.type = 'go_to_jail' THEN
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'p'], '10');
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'true');
                v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');

                v_lg := v_lg || to_jsonb(v_cur_player.name || ' foi para a Prisão.');
                v_ph := 'roll';

            -- Sorte/Revés (C)
            ELSIF v_square.type IN ('sorte', 'reves') THEN
                -- Sortear carta
                SELECT * INTO v_card FROM cards WHERE type = v_square.type ORDER BY random() * weight LIMIT 1;
                v_lg := v_lg || to_jsonb('Sorte ou Revés: ' || v_card.text);

                IF v_card.effect_type = 'go' THEN
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'p'], '0');
                    v_new_money := (v_pl->v_cur_pid->>'m')::int + v_salary;
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_new_money));
                ELSIF v_card.effect_type = 'jail' THEN
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'p'], '10');
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'true');
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');

                    v_ph := 'roll';
                ELSIF v_card.effect_type = 'money' THEN
                    v_new_money := (v_pl->v_cur_pid->>'m')::int + (v_card.effect_data->>'amount')::int;
                    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_new_money));
                END IF;

            ELSE
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' parou em ' || v_square.name || '.');
            END IF;
        END IF;
    END IF;

    -- Verificar falência (dinheiro < 0)
    v_new_money := COALESCE((v_patch->'pl'->v_cur_pid->>'m')::int, (v_pl->v_cur_pid->>'m')::int);
    IF v_new_money < 0 THEN
        -- Vender imóveis ao banco por 50%
        FOR v_key IN SELECT * FROM jsonb_object_keys(v_data->'ow')
        LOOP
            IF NULLIF(v_data->'ow'->>v_key, '') = v_cur_pid AND v_new_money < 0 THEN
                SELECT * INTO v_square FROM board_squares WHERE position = (v_key)::int;
                v_new_money := v_new_money + (v_square.price / 2);
                v_ow := v_ow || jsonb_build_object(v_key, '');
                v_iv := v_iv || jsonb_build_object(v_key, jsonb_build_object('invested', false, 'houses', 0, 'hotel', false, 'mortgaged', false));
                v_lg := v_lg || to_jsonb(v_cur_player.name || ' vendeu ' || v_square.name || ' ao banco: +' || (v_square.price / 2));
            END IF;
        END LOOP;
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(GREATEST(v_new_money, 0)));

        IF v_new_money < 0 THEN
            -- Ainda negativo: falência
            IF v_due IS NOT NULL THEN
                v_cash := v_cash || jsonb_build_object(v_due::text, (v_pl->v_due::text->>'m')::int + v_new_money);
            END IF;
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'a'], '0');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], '0');
            v_lg := v_lg || to_jsonb(v_cur_player.name || ' faliu.');
        END IF;
    END IF;

    -- Aplicar cash aos credores
    FOR v_key IN SELECT * FROM jsonb_object_keys(v_cash)
    LOOP
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_key, 'm'], to_jsonb((v_cash->>v_key)::int));
    END LOOP;

    -- Considerar as alterações deste turno ao contar jogadores ativos.
    v_pl := jsonb_merge_recursive(v_pl, COALESCE(v_patch->'pl', '{}'::jsonb));

    -- Próximo turno
    IF v_ph = 'roll' THEN
        v_alive_count := 0;
        FOR i IN 0..jsonb_array_length(v_ord)-1 LOOP
            IF (v_pl->(v_ord->>i)->>'a')::int = 1 THEN
                v_alive_count := v_alive_count + 1;
            END IF;
        END LOOP;

        IF v_alive_count < 2 THEN
            -- Fim de jogo
            FOR i IN 0..jsonb_array_length(v_ord)-1 LOOP
                IF (v_pl->(v_ord->>i)->>'a')::int = 1 THEN
                    v_winner := (v_ord->>i);
                END IF;
            END LOOP;
            v_patch := v_patch || jsonb_build_object('st', 'over', 'win', v_winner::text);
        ELSE
            v_new_t := _next_alive_player(v_ord, v_pl, (v_data->>'t')::int);
            v_patch := v_patch || jsonb_build_object('t', v_new_t);
        END IF;
    END IF;

    -- Merge final
    v_patch := v_patch || jsonb_build_object(
        'ev', jsonb_build_object('n', v_ev_n, 'a', v_die1, 'b', v_die2, 'doubles_count', v_doubles_count, 'total', v_total, 'go_to_jail', v_go_to_jail),
        'ph', v_ph,
        'ow', v_ow,
        'iv', v_iv,
        'rt', v_rt,
        'lg', (v_lg || v_data->'lg'),
        'ts', extract(epoch FROM NOW()) * 1000
    );

    -- Limitar o histórico aos seis eventos mais recentes, como a interface espera.
    SELECT COALESCE(jsonb_agg(item ORDER BY ordinality), '[]'::jsonb)
      INTO v_lg
      FROM jsonb_array_elements(v_lg || COALESCE(v_data->'lg', '[]'::jsonb)) WITH ORDINALITY AS log_items(item, ordinality)
     WHERE ordinality <= 6;
    v_patch := v_patch || jsonb_build_object('lg', v_lg);

    -- Atualizar via merge_room_data
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);

    RETURN jsonb_build_object(
        'die1', v_die1, 'die2', v_die2, 'total', v_total,
        'is_double', v_is_double, 'doubles_count', v_doubles_count,
        'go_to_jail', v_go_to_jail, 'new_position', v_new_pos,
        'passed_go', v_passed_go, 'salary', CASE WHEN v_passed_go THEN v_salary ELSE 0 END,
        'phase', v_ph
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

CREATE OR REPLACE FUNCTION leave_jail(p_code TEXT, p_player_id UUID, p_method TEXT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_cur_player RECORD;
    v_fine INT;
    v_money INT;
    v_patch JSONB := '{"pl":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl');
    -- A fiança acompanha o salário configurado na sala.
    v_fine := GREATEST(0, COALESCE((v_data->'cfg'->>'salary')::int, 2000));

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    SELECT
        v_data->'pl'->v_cur_pid->>'n' AS name,
        COALESCE((v_data->'pl'->v_cur_pid->>'in_jail')::boolean, FALSE)
            OR COALESCE((v_data->'pl'->v_cur_pid->>'sk')::integer, 0) > 0 AS in_jail
    INTO v_cur_player;
    IF NOT v_cur_player.in_jail THEN
        RAISE EXCEPTION 'not_in_jail' USING ERRCODE = 'P0019';
    END IF;

    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;

    CASE p_method
        WHEN 'pay_fine' THEN
            IF v_money < v_fine THEN RAISE EXCEPTION 'insufficient_funds' USING ERRCODE = 'P0015'; END IF;
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money - v_fine));
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'false');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');
            v_lg := v_lg || to_jsonb(v_cur_player.name || ' pagou fiança de ' || v_fine || ' e saiu da Prisão.');

        WHEN 'use_card' THEN
            IF COALESCE((v_data->'pl'->v_cur_pid->>'jail_cards')::int, 0) <= 0 THEN
                RAISE EXCEPTION 'no_jail_card' USING ERRCODE = 'P0020';
            END IF;
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_cards'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'jail_cards')::int, 0) - 1));
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'sk'], '0');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'in_jail'], 'false');
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], '0');
            v_lg := v_lg || to_jsonb(v_cur_player.name || ' usou carta "Saia da Prisão".');

        WHEN 'roll_doubles' THEN
            -- Tentativa de dobrados é feita via roll_dice
            v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'jail_turns'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'jail_turns')::int, 0) + 1));
            v_lg := v_lg || to_jsonb(v_cur_player.name || ' tenta tirar dobrados para sair da Prisão.');

        ELSE
            RAISE EXCEPTION 'invalid_method' USING ERRCODE = 'P0021';
    END CASE;

    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);

    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'method', p_method);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;
