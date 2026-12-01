-- ========================================
-- BANCO IMOBILIÁRIO - RPCs DE LÓGICA DE JOGO (Fase 3)
-- Execute APÓS o 01_schema.sql
-- ========================================

-- Constantes do jogo (para uso nos RPCs)
-- O estado de partida é armazenado em rooms.data (JSONB), conforme 01_schema.sql.
-- Valores do tabuleiro são mantidos em public.board_squares.

-- ========================================
-- BANCO IMOBILIÁRIO - RPCs COMPATÍVEIS COM 01_schema.sql
-- Execute APÓS executar 01_schema.sql.
-- Este arquivo usa o estado JSONB guardado em public.rooms.
-- ========================================

-- Corrige a política de leitura: jogadores locais usam chaves Lxxxx no JSON.
DROP POLICY IF EXISTS "rooms_member_select" ON public.rooms;
CREATE POLICY "rooms_member_select" ON public.rooms
    FOR SELECT USING (
        auth.uid() = host
        OR EXISTS (
            SELECT 1
            FROM jsonb_each(COALESCE(data->'pl', '{}'::jsonb)) AS member(player_key, player_data)
            WHERE member.player_key = auth.uid()::text
               OR member.player_data->>'o' = auth.uid()::text
        )
        OR EXISTS (
            SELECT 1 FROM public.profiles
            WHERE id = auth.uid() AND is_admin
        )
    );

-- Dados fixos do tabuleiro usados pelas funções do jogo.
CREATE TABLE IF NOT EXISTS public.board_squares (
    position INTEGER PRIMARY KEY CHECK (position BETWEEN 0 AND 39),
    name TEXT NOT NULL,
    type TEXT NOT NULL,
    price INTEGER NOT NULL DEFAULT 0,
    group_id TEXT,
    rent_base INTEGER NOT NULL DEFAULT 0,
    rent_1_house INTEGER NOT NULL DEFAULT 0,
    rent_2_houses INTEGER NOT NULL DEFAULT 0,
    rent_3_houses INTEGER NOT NULL DEFAULT 0,
    rent_4_houses INTEGER NOT NULL DEFAULT 0,
    rent_hotel INTEGER NOT NULL DEFAULT 0,
    build_cost INTEGER NOT NULL DEFAULT 0,
    mortgage_value INTEGER NOT NULL DEFAULT 0
);

INSERT INTO public.board_squares
(position, name, type, price, group_id, rent_base, rent_1_house, rent_2_houses,
 rent_3_houses, rent_4_houses, rent_hotel, build_cost, mortgage_value)
VALUES
(0, 'Início', 'start', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(1, 'Leblon', 'property', 600, '0', 200, 400, 600, 800, 1000, 1200, 300, 300),
(2, 'Ipanema', 'property', 600, '0', 200, 400, 600, 800, 1000, 1200, 300, 300),
(3, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(4, 'Imposto de Renda', 'tax', 2000, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(5, 'Terminal Aéreo', 'estacao', 2000, 'estacao', 0, 0, 0, 0, 0, 0, 0, 1000),
(6, 'Copacabana', 'property', 1000, '1', 300, 600, 900, 1200, 1500, 1800, 500, 500),
(7, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(8, 'Botafogo', 'property', 1000, '1', 300, 600, 900, 1200, 1500, 1800, 500, 500),
(9, 'Flamengo', 'property', 1200, '1', 350, 700, 1050, 1400, 1750, 2100, 600, 600),
(10, 'Prisão', 'jail', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(11, 'Pinheiros', 'property', 1400, '2', 450, 900, 1350, 1800, 2250, 2700, 700, 700),
(12, 'Cia. de Energia', 'companhia', 1500, 'companhia', 0, 0, 0, 0, 0, 0, 0, 750),
(13, 'Vila Madalena', 'property', 1400, '2', 450, 900, 1350, 1800, 2250, 2700, 700, 700),
(14, 'Moema', 'property', 1600, '2', 500, 1000, 1500, 2000, 2500, 3000, 800, 800),
(15, 'Terminal Rodoviário', 'estacao', 2000, 'estacao', 0, 0, 0, 0, 0, 0, 0, 1000),
(16, 'Santa Teresa', 'property', 1800, '3', 550, 1100, 1650, 2200, 2750, 3300, 900, 900),
(17, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(18, 'Lapa', 'property', 1800, '3', 550, 1100, 1650, 2200, 2750, 3300, 900, 900),
(19, 'Tijuca', 'property', 2000, '3', 600, 1200, 1800, 2400, 3000, 3600, 1000, 1000),
(20, 'Parada Livre', 'free', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(21, 'Savassi', 'property', 2200, '4', 700, 1400, 2100, 2800, 3500, 4200, 1100, 1100),
(22, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(23, 'Lourdes', 'property', 2200, '4', 700, 1400, 2100, 2800, 3500, 4200, 1100, 1100),
(24, 'Funcionários', 'property', 2400, '4', 750, 1500, 2250, 3000, 3750, 4500, 1200, 1200),
(25, 'Terminal Marítimo', 'estacao', 2000, 'estacao', 0, 0, 0, 0, 0, 0, 0, 1000),
(26, 'Boa Viagem', 'property', 2600, '5', 800, 1600, 2400, 3200, 4000, 4800, 1300, 1300),
(27, 'Pituba', 'property', 2600, '5', 800, 1600, 2400, 3200, 4000, 4800, 1300, 1300),
(28, 'Cia. de Água', 'companhia', 1500, 'companhia', 0, 0, 0, 0, 0, 0, 0, 750),
(29, 'Meireles', 'property', 2800, '5', 850, 1700, 2550, 3400, 4250, 5100, 1400, 1400),
(30, 'Vá para a Prisão', 'go_to_jail', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(31, 'Jardins', 'property', 3000, '6', 900, 1800, 2700, 3600, 4500, 5400, 1500, 1500),
(32, 'Itaim Bibi', 'property', 3000, '6', 900, 1800, 2700, 3600, 4500, 5400, 1500, 1500),
(33, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(34, 'Av. Paulista', 'property', 3200, '6', 1000, 2000, 3000, 4000, 5000, 6000, 1600, 1600),
(35, 'Terminal Ferroviário', 'estacao', 2000, 'estacao', 0, 0, 0, 0, 0, 0, 0, 1000),
(36, 'Sorte ou Revés', 'sorte', 0, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(37, 'Asa Sul', 'property', 3500, '7', 1050, 2100, 3150, 4200, 5250, 6300, 1750, 1750),
(38, 'Taxa de Luxo', 'tax', 1000, NULL, 0, 0, 0, 0, 0, 0, 0, 0),
(39, 'Lago Sul', 'property', 4000, '7', 1200, 2400, 3600, 4800, 6000, 7200, 2000, 2000)
ON CONFLICT (position) DO UPDATE SET
    name = EXCLUDED.name, type = EXCLUDED.type, price = EXCLUDED.price,
    group_id = EXCLUDED.group_id, rent_base = EXCLUDED.rent_base,
    rent_1_house = EXCLUDED.rent_1_house, rent_2_houses = EXCLUDED.rent_2_houses,
    rent_3_houses = EXCLUDED.rent_3_houses, rent_4_houses = EXCLUDED.rent_4_houses,
    rent_hotel = EXCLUDED.rent_hotel, build_cost = EXCLUDED.build_cost,
    mortgage_value = EXCLUDED.mortgage_value;

CREATE TABLE IF NOT EXISTS public.cards (
    id BIGSERIAL PRIMARY KEY,
    type TEXT NOT NULL CHECK (type IN ('sorte', 'reves')),
    weight INTEGER NOT NULL DEFAULT 1 CHECK (weight > 0),
    text TEXT NOT NULL,
    effect_type TEXT NOT NULL CHECK (effect_type IN ('go', 'jail', 'money')),
    effect_data JSONB NOT NULL DEFAULT '{}'::jsonb
);

-- Cartas do jogo fornecidas pelo projeto.
INSERT INTO public.cards (type, weight, text, effect_type, effect_data)
SELECT 'sorte', 1, c.text, c.effect_type, c.effect_data
FROM (VALUES
    ('Você ganhou na loteria: receba R$ 1.500.', 'money', '{"amount":1500}'::jsonb),
    ('Conserto do carro: pague R$ 800.', 'money', '{"amount":-800}'::jsonb),
    ('Aniversário: receba R$ 500.', 'money', '{"amount":500}'::jsonb),
    ('Multa de trânsito: pague R$ 600.', 'money', '{"amount":-600}'::jsonb),
    ('Restituição do imposto: receba R$ 1.000.', 'money', '{"amount":1000}'::jsonb),
    ('IPTU atrasado: pague R$ 1.200.', 'money', '{"amount":-1200}'::jsonb),
    ('Avance até o Início e receba o salário.', 'go', '{}'::jsonb),
    ('Vá direto para a Prisão.', 'jail', '{}'::jsonb)
) AS c(text, effect_type, effect_data)
WHERE NOT EXISTS (SELECT 1 FROM public.cards WHERE type = 'sorte');

-- As funções consultam os jogadores diretamente em rooms.data->'pl'.
REVOKE ALL ON public.board_squares, public.cards FROM anon, authenticated;

-- Recria as RPCs de início/reinício com a variável de loop declarada.
-- O primeiro SQL deixava v_key sem declaração nessas duas funções.
CREATE OR REPLACE FUNCTION public.start_game(p_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room public.rooms%ROWTYPE;
    v_pl JSONB;
    v_ord JSONB;
    v_new_data JSONB;
    v_key TEXT;
    v_version BIGINT;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_room FROM public.rooms WHERE code = upper(p_code) FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;
    IF v_room.data->>'st' <> 'lobby' THEN
        RAISE EXCEPTION 'game_already_started' USING ERRCODE = 'P0004';
    END IF;

    v_pl := COALESCE(v_room.data->'pl', '{}'::jsonb);
    SELECT jsonb_agg(player_key ORDER BY (v_pl->player_key->>'seat')::int)
      INTO v_ord
      FROM jsonb_object_keys(v_pl) AS players(player_key)
     WHERE COALESCE((v_pl->player_key->>'a')::int, 1) = 1;

    IF COALESCE(jsonb_array_length(v_ord), 0) < 2 THEN
        RAISE EXCEPTION 'need_two_players' USING ERRCODE = 'P0008';
    END IF;

    v_new_data := v_room.data;
    v_new_data := jsonb_set(v_new_data, '{st}', to_jsonb('play'::text));
    v_new_data := jsonb_set(v_new_data, '{ord}', v_ord);
    v_new_data := jsonb_set(v_new_data, '{t}', '0'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{ph}', to_jsonb('roll'::text));
    v_new_data := jsonb_set(v_new_data, '{ow}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{rt}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{iv}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{lg}', '[]'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{win}', to_jsonb(''::text));
    v_new_data := jsonb_set(v_new_data, '{ev}', jsonb_build_object('n', 0, 'a', 1, 'b', 1));
    v_new_data := jsonb_set(v_new_data, '{ts}', to_jsonb(extract(epoch FROM now()) * 1000));

    FOR v_key IN SELECT jsonb_object_keys(v_pl)
    LOOP
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'm'], to_jsonb(COALESCE((v_room.data->'cfg'->>'money')::int, 15000)));
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'p'], '0'::jsonb);
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'a'], '1'::jsonb);
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'sk'], '0'::jsonb);
    END LOOP;

    UPDATE public.rooms
       SET data = v_new_data, version = version + 1
     WHERE code = v_room.code
     RETURNING data, version INTO v_new_data, v_version;

    RETURN jsonb_build_object('data', v_new_data, 'version', v_version);
END;
$$;

CREATE OR REPLACE FUNCTION public.restart_game(p_code TEXT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room public.rooms%ROWTYPE;
    v_pl JSONB;
    v_ord JSONB;
    v_new_data JSONB;
    v_key TEXT;
    v_version BIGINT;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_room FROM public.rooms WHERE code = upper(p_code) FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;

    v_pl := COALESCE(v_room.data->'pl', '{}'::jsonb);
    SELECT jsonb_agg(player_key ORDER BY (v_pl->player_key->>'seat')::int)
      INTO v_ord
      FROM jsonb_object_keys(v_pl) AS players(player_key)
     WHERE COALESCE((v_pl->player_key->>'a')::int, 1) = 1;

    IF COALESCE(jsonb_array_length(v_ord), 0) < 2 THEN
        RAISE EXCEPTION 'need_two_players' USING ERRCODE = 'P0008';
    END IF;

    v_new_data := v_room.data;
    v_new_data := jsonb_set(v_new_data, '{st}', to_jsonb('play'::text));
    v_new_data := jsonb_set(v_new_data, '{ord}', v_ord);
    v_new_data := jsonb_set(v_new_data, '{t}', '0'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{ph}', to_jsonb('roll'::text));
    v_new_data := jsonb_set(v_new_data, '{ow}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{rt}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{iv}', '{}'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{lg}', '[]'::jsonb);
    v_new_data := jsonb_set(v_new_data, '{win}', to_jsonb(''::text));
    v_new_data := jsonb_set(v_new_data, '{ev}', jsonb_build_object('n', 0, 'a', 1, 'b', 1));
    v_new_data := jsonb_set(v_new_data, '{ts}', to_jsonb(extract(epoch FROM now()) * 1000));

    FOR v_key IN SELECT jsonb_object_keys(v_pl)
    LOOP
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'm'], to_jsonb(COALESCE((v_room.data->'cfg'->>'money')::int, 15000)));
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'p'], '0'::jsonb);
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'a'], '1'::jsonb);
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'sk'], '0'::jsonb);
    END LOOP;

    UPDATE public.rooms
       SET data = v_new_data, version = version + 1
     WHERE code = v_room.code
     RETURNING data, version INTO v_new_data, v_version;

    RETURN jsonb_build_object('data', v_new_data, 'version', v_version);
END;
$$;

-- ========================================
-- HELPERS INTERNOS
-- ========================================

-- Obter dados da sala com lock
CREATE OR REPLACE FUNCTION _lock_room(p_code TEXT)
RETURNS rooms AS $$
DECLARE
    v_room RECORD;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code) FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001'; END IF;
    RETURN v_room;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- Verificar se jogador é dono da vez (ou jogador local dele)
CREATE OR REPLACE FUNCTION _is_player_owner(p_room_data JSONB, p_player_id UUID, p_turn_player_id TEXT)
RETURNS BOOLEAN AS $$
DECLARE
    v_owner TEXT;
BEGIN
    -- Jogador da vez
    IF p_player_id::text = p_turn_player_id THEN RETURN TRUE; END IF;
    -- Jogador local (mesmo owner)
    v_owner := NULLIF(p_room_data->'pl'->p_turn_player_id->>'o', '');
    IF p_player_id::text = v_owner THEN RETURN TRUE; END IF;
    RETURN FALSE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER IMMUTABLE SET search_path = public, pg_temp;

-- Próximo jogador vivo
CREATE OR REPLACE FUNCTION _next_alive_player(p_ord JSONB, p_pl JSONB, p_start_idx INT)
RETURNS INT AS $$
DECLARE
    v_len INT := jsonb_array_length(p_ord);
    v_idx INT := p_start_idx;
    v_pid TEXT;
BEGIN
    LOOP
        v_idx := (v_idx + 1) % v_len;
        v_pid := p_ord->>v_idx;
        IF (p_pl->v_pid->>'a')::int = 1 THEN
            RETURN v_idx;
        END IF;
    END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER IMMUTABLE SET search_path = public, pg_temp;

-- Calcular aluguel (lógica completa do servidor)
CREATE OR REPLACE FUNCTION _calculate_rent(p_room_data JSONB, p_property_idx INT)
RETURNS INT AS $$
DECLARE
    v_square RECORD;
    v_prop_data TEXT;
    v_owner_id TEXT;
    v_owned_count INT;
    v_total_in_group INT;
    v_group_id TEXT;
    v_has_hotel BOOLEAN;
    v_houses INT;
    v_base_rent INT;
    v_rent INT;
    v_dice_total INT;
BEGIN
    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    IF NOT FOUND THEN RETURN 0; END IF;

    v_prop_data := NULLIF(p_room_data->'ow'->>p_property_idx::text, '');
    IF v_prop_data IS NULL THEN RETURN 0; END IF;
    v_owner_id := v_prop_data;

    -- Verificar hipoteca
    IF COALESCE((p_room_data->'iv'->p_property_idx::text->>'mortgaged')::boolean, FALSE) THEN RETURN 0; END IF;
    -- Nota: hipoteca seria em game_properties, mas no JSONB da sala não temos separado
    -- Vamos assumir que se não tem iv/rt, não está hipotecado

    -- Estações
    IF v_square.group_id = 'estacao' THEN
        SELECT COUNT(*) INTO v_owned_count
        FROM jsonb_each(p_room_data->'ow') o(k, v)
        JOIN board_squares bs ON bs.position = (o.k)::int
        WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = 'estacao';
        v_rent := CASE v_owned_count WHEN 1 THEN 250 WHEN 2 THEN 500 WHEN 3 THEN 1000 WHEN 4 THEN 2000 ELSE 0 END;
        RETURN v_rent;
    END IF;

    -- Companhias
    IF v_square.group_id = 'companhia' THEN
        SELECT COUNT(*) INTO v_owned_count
        FROM jsonb_each(p_room_data->'ow') o(k, v)
        JOIN board_squares bs ON bs.position = (o.k)::int
        WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = 'companhia';
        v_dice_total := COALESCE((p_room_data->'ev'->>'total')::int, 7);
        v_rent := v_dice_total * CASE WHEN v_owned_count = 2 THEN 10 ELSE 4 END;
        RETURN v_rent;
    END IF;

    -- Propriedades normais
    v_group_id := v_square.group_id;
    SELECT COUNT(*) INTO v_total_in_group FROM board_squares WHERE group_id = v_group_id;
    SELECT COUNT(*) INTO v_owned_count
    FROM jsonb_each(p_room_data->'ow') o(k, v)
    JOIN board_squares bs ON bs.position = (o.k)::int
    WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = v_group_id;

    v_has_hotel := COALESCE((p_room_data->'iv'->p_property_idx::text->>'hotel')::boolean, FALSE);
    v_houses := COALESCE((p_room_data->'iv'->p_property_idx::text->>'houses')::int, 0);
    v_base_rent := COALESCE((p_room_data->'rt'->>p_property_idx::text)::int, v_square.rent_base);

    IF v_has_hotel THEN
        v_rent := v_square.rent_hotel;
    ELSIF v_houses > 0 THEN
        v_rent := CASE v_houses
            WHEN 1 THEN v_square.rent_1_house
            WHEN 2 THEN v_square.rent_2_houses
            WHEN 3 THEN v_square.rent_3_houses
            WHEN 4 THEN v_square.rent_4_houses
            ELSE v_base_rent END;
    ELSE
        v_rent := v_base_rent;
        IF v_owned_count = v_total_in_group THEN
            v_rent := v_rent * 2;
        END IF;
    END IF;

    -- Investimento dobra aluguel
    IF COALESCE((p_room_data->'iv'->p_property_idx::text->>'invested')::boolean, FALSE) THEN
        v_rent := v_rent * 2;
    END IF;

    RETURN v_rent;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- Verifica que o UUID recebido pertence à sessão autenticada atual.
CREATE OR REPLACE FUNCTION public._assert_authenticated_actor(p_actor UUID)
RETURNS VOID
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    IF auth.uid() IS NULL OR auth.uid() <> p_actor THEN
        RAISE EXCEPTION 'not_authenticated' USING ERRCODE = '42501';
    END IF;
END;
$$;

-- ========================================
-- RPC: ROLAR DADOS (servidor sorteia, valida vez, calcula tudo)
-- ========================================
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

-- ========================================
-- RPC: COMPRAR PROPRIEDADE (fase buy)
-- ========================================
CREATE OR REPLACE FUNCTION buy_property(p_code TEXT, p_player_id UUID, p_yes BOOLEAN)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_cur_player RECORD;
    v_pos INT;
    v_square RECORD;
    v_price INT;
    v_money INT;
    v_patch JSONB := '{"pl":{},"ow":{},"rt":{},"iv":{}}';
    v_lg JSONB := '[]';
    v_rent_default INT;
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'ow', COALESCE(v_data->'ow', '{}'::jsonb), 'rt', COALESCE(v_data->'rt', '{}'::jsonb), 'iv', COALESCE(v_data->'iv', '{}'::jsonb));
    IF v_data->>'ph' <> 'buy' THEN RAISE EXCEPTION 'invalid_phase' USING ERRCODE = 'P0014'; END IF;

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    SELECT v_data->'pl'->v_cur_pid->>'n' AS name
    INTO v_cur_player;
    v_pos := (v_data->'pl'->v_cur_pid->>'p')::int;
    SELECT * INTO v_square FROM board_squares WHERE position = v_pos;
    v_price := v_square.price;
    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;

    IF p_yes THEN
        IF v_money < v_price THEN RAISE EXCEPTION 'insufficient_funds' USING ERRCODE = 'P0015'; END IF;
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money - v_price));
        v_patch := jsonb_set(v_patch, ARRAY['ow', v_pos::text], to_jsonb(v_cur_pid));
        -- Aluguel padrão: 50% do limite, arredondado para 50
        v_rent_default := round((ceil(v_price * 0.6 / 50.0) * 50) * 0.5 / 50.0) * 50;
        v_patch := jsonb_set(v_patch, ARRAY['rt', v_pos::text], to_jsonb(v_rent_default));
        v_patch := jsonb_set(v_patch, ARRAY['iv', v_pos::text], '{"invested":false,"houses":0,"hotel":false}');
        v_lg := v_lg || to_jsonb(v_cur_player.name || ' comprou ' || v_square.name || '.');
    ELSE
        v_lg := v_lg || to_jsonb(v_cur_player.name || ' não comprou ' || v_square.name || '.');
    END IF;

    -- Próximo jogador
    v_patch := v_patch || jsonb_build_object(
        'ph', 'roll',
        't', _next_alive_player(v_data->'ord', v_data->'pl', (v_data->>'t')::int),
        'lg', (v_lg || v_data->'lg'),
        'ts', extract(epoch FROM NOW()) * 1000
    );

    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: INVESTIR (construir casa/hotel)
-- ========================================
CREATE OR REPLACE FUNCTION invest_property(p_code TEXT, p_player_id UUID, p_property_idx INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_owner_id TEXT;
    v_cur_player RECORD;
    v_square RECORD;
    v_iv JSONB;
    v_cost INT;
    v_money INT;
    v_patch JSONB := '{"pl":{},"iv":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'iv', COALESCE(v_data->'iv', '{}'::jsonb));
    IF v_data->>'st' <> 'play' THEN RAISE EXCEPTION 'game_not_playing' USING ERRCODE = 'P0009'; END IF;

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    -- Só pode investir na própria vez E ser dono do jogador da vez
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    -- Verificar se é dono da propriedade
    IF NOT (v_data->'ow' ? p_property_idx::text) THEN
        RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016';
    END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');
    IF v_owner_id IS NULL OR v_owner_id <> v_cur_pid THEN
        RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016';
    END IF;

    -- Já investiu?
    v_iv := v_data->'iv'->p_property_idx::text;
    IF v_iv IS NOT NULL AND (v_iv->>'invested')::bool THEN
        RAISE EXCEPTION 'already_invested' USING ERRCODE = 'P0017';
    END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_cost := ceil(v_square.price / 20) * 10;
    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;
    IF v_money < v_cost THEN RAISE EXCEPTION 'insufficient_funds' USING ERRCODE = 'P0015'; END IF;

    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money - v_cost));
    v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], '{"invested":true,"houses":0,"hotel":false}');
    v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' investiu ' || v_cost || ' em ' || v_square.name || ': aluguel dobrado.');

    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);

    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'new_balance', v_money - v_cost);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: DEFINIR ALUGUEL (slider)
-- ========================================
CREATE OR REPLACE FUNCTION set_rent(p_code TEXT, p_player_id UUID, p_property_idx INT, p_rent INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_owner_id TEXT;
    v_square RECORD;
    v_limit INT;
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;

    IF NOT (v_data->'ow' ? p_property_idx::text) THEN
        RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016';
    END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');

    -- Só o dono da propriedade (ou host?) pode mudar aluguel
    -- Regra: só o owner do jogador que possui a propriedade
    IF v_owner_id IS NULL OR NOT _is_player_owner(v_data, p_player_id, v_owner_id) THEN
        -- Verificar se é jogador local do owner
        IF NOT _is_player_owner(v_data, p_player_id, v_owner_id) THEN
            RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016';
        END IF;
    END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_limit := ceil(v_square.price * 0.6 / 50) * 50;

    IF p_rent < 50 OR p_rent > v_limit OR p_rent % 50 <> 0 THEN
        RAISE EXCEPTION 'invalid_rent' USING ERRCODE = 'P0018';
    END IF;

    PERFORM merge_room_data(v_room.code, jsonb_build_object('rt', jsonb_build_object(p_property_idx::text, p_rent)), v_room.version);
    RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: PULAR VEZ (só host)
-- ========================================
CREATE OR REPLACE FUNCTION skip_turn(p_code TEXT, p_player_id UUID)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_host UUID;
    v_patch JSONB;
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_host := v_room.host;

    IF v_host <> p_player_id THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;

    v_patch := jsonb_build_object(
        't', _next_alive_player(v_data->'ord', v_data->'pl', (v_data->>'t')::int),
        'ph', 'roll',
        'lg', (jsonb_build_array('Vez de ' || (v_data->'pl'->(v_data->'ord'->>(v_data->>'t')::int)->>'n') || ' pulada.') || v_data->'lg'),
        'ts', extract(epoch FROM NOW()) * 1000
    );

    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: EXPULSAR JOGADOR (só host)
-- ========================================
CREATE OR REPLACE FUNCTION kick_player(p_code TEXT, p_host_id UUID, p_target_player_id TEXT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_host UUID;
    v_patch JSONB := '{"pl":{}}';
    v_ow JSONB := '{}';
    v_iv JSONB := '{}';
    v_pl JSONB;
    v_lg JSONB := '[]';
    v_alive_count INT;
    v_new_t INT;
    v_target_name TEXT;
    v_key TEXT;
    i INT;
BEGIN
    PERFORM public._assert_authenticated_actor(p_host_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl');
    v_ow := COALESCE(v_data->'ow', '{}'::jsonb);
    v_iv := COALESCE(v_data->'iv', '{}'::jsonb);
    v_host := v_room.host;

    IF v_host <> p_host_id THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;

    IF NOT (v_data->'pl' ? p_target_player_id) THEN
        RAISE EXCEPTION 'player_not_found' USING ERRCODE = 'P0011';
    END IF;

    v_target_name := v_data->'pl'->p_target_player_id->>'n';

    -- Eliminar jogador
    v_patch := jsonb_set(v_patch, ARRAY['pl', p_target_player_id, 'a'], '0');
    v_patch := jsonb_set(v_patch, ARRAY['pl', p_target_player_id, 'm'], '0');

    -- Imóveis voltam ao banco
    FOR v_key IN SELECT * FROM jsonb_object_keys(v_data->'ow')
    LOOP
        IF NULLIF(v_data->'ow'->>v_key, '') = p_target_player_id THEN
            v_ow := v_ow || jsonb_build_object(v_key, '');
            v_iv := v_iv || jsonb_build_object(v_key, jsonb_build_object('invested', false, 'houses', 0, 'hotel', false, 'mortgaged', false));
        END IF;
    END LOOP;

    v_lg := v_lg || to_jsonb(v_target_name || ' foi expulso da partida.');

    -- Se era a vez dele, passar turno
    v_pl := jsonb_merge_recursive(v_data->'pl', v_patch->'pl');
    v_alive_count := 0;
    FOR i IN 0..jsonb_array_length(v_data->'ord')-1 LOOP
        IF COALESCE((v_pl->(v_data->'ord'->>i)->>'a')::int, 0) = 1 THEN
            v_alive_count := v_alive_count + 1;
        END IF;
    END LOOP;

    IF v_alive_count < 2 THEN
        v_patch := v_patch || jsonb_build_object('st', 'over', 'win', '');
    ELSIF (v_data->'ord'->>(v_data->>'t')::int) = p_target_player_id THEN
        v_new_t := _next_alive_player(v_data->'ord', v_pl, (v_data->>'t')::int);
        v_patch := v_patch || jsonb_build_object('t', v_new_t, 'ph', 'roll');
    END IF;

    v_patch := v_patch || jsonb_build_object('ow', v_ow, 'iv', v_iv, 'lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);

    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: SAIR DA PRISÃO
-- ========================================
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

-- ========================================
-- RPC: CONSTRUIR CASA (build_house)
-- ========================================
CREATE OR REPLACE FUNCTION build_house(p_code TEXT, p_player_id UUID, p_property_idx INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_owner_id TEXT;
    v_cur_player RECORD;
    v_square RECORD;
    v_iv JSONB;
    v_group_id TEXT;
    v_build_cost INT;
    v_owned_count INT;
    v_total_in_group INT;
    v_houses INT;
    v_has_hotel BOOLEAN;
    v_money INT;
    v_house_counts INT[];
    v_min_houses INT;
    v_max_houses INT;
    v_current_houses INT;
    v_patch JSONB := '{"pl":{},"iv":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'iv', COALESCE(v_data->'iv', '{}'::jsonb));
    IF v_data->>'st' <> 'play' THEN RAISE EXCEPTION 'game_not_playing' USING ERRCODE = 'P0009'; END IF;

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    -- Verificar dono da propriedade
    IF NOT (v_data->'ow' ? p_property_idx::text) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');
    IF v_owner_id IS NULL OR v_owner_id <> v_cur_pid THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_group_id := v_square.group_id;
    v_build_cost := v_square.build_cost;
    IF v_build_cost = 0 THEN RAISE EXCEPTION 'cannot_build' USING ERRCODE = 'P0022'; END IF;

    v_iv := v_data->'iv'->p_property_idx::text;
    v_houses := COALESCE((v_iv->>'houses')::int, 0);
    v_has_hotel := COALESCE((v_iv->>'hotel')::bool, FALSE);
    IF v_has_hotel THEN RAISE EXCEPTION 'has_hotel' USING ERRCODE = 'P0023'; END IF;
    IF v_houses >= 4 THEN RAISE EXCEPTION 'max_houses' USING ERRCODE = 'P0024'; END IF;

    -- Grupo completo?
    SELECT COUNT(*) INTO v_total_in_group FROM board_squares WHERE group_id = v_group_id;
    SELECT COUNT(*) INTO v_owned_count
    FROM jsonb_each(v_data->'ow') o(k, v)
    JOIN board_squares bs ON bs.position = (o.k)::int
    WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = v_group_id;
    IF v_owned_count <> v_total_in_group THEN RAISE EXCEPTION 'group_not_complete' USING ERRCODE = 'P0025'; END IF;

    -- Nenhuma hipotecada no grupo
    IF EXISTS (
        SELECT 1 FROM jsonb_each(v_data->'ow') o(k, v)
        JOIN board_squares bs ON bs.position = (o.k)::int
        WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = v_group_id
        AND (v_data->'iv'->o.k->>'mortgaged')::bool = TRUE
    ) THEN
        RAISE EXCEPTION 'mortgaged_in_group' USING ERRCODE = 'P0026';
    END IF;

    -- Construção uniforme
    v_house_counts := ARRAY(
        SELECT COALESCE((v_data->'iv'->o.k->>'houses')::int, 0) + CASE WHEN COALESCE((v_data->'iv'->o.k->>'hotel')::bool, FALSE) THEN 5 ELSE 0 END
        FROM jsonb_each(v_data->'ow') o(k, v)
        JOIN board_squares bs ON bs.position = (o.k)::int
        WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = v_group_id
        ORDER BY bs.position
    );
    v_current_houses := v_houses;
    SELECT min(x), max(x) INTO v_min_houses, v_max_houses FROM unnest(v_house_counts) AS x;
    IF v_current_houses > v_min_houses THEN RAISE EXCEPTION 'uneven_build' USING ERRCODE = 'P0027'; END IF;

    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;
    IF v_money < v_build_cost THEN RAISE EXCEPTION 'insufficient_funds' USING ERRCODE = 'P0015'; END IF;

    -- Construir
    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money - v_build_cost));
    IF v_houses = 4 THEN
        v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], '{"invested":false,"houses":0,"hotel":true}');
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'hotels_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'hotels_count')::int, 0) + 1));
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'houses_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'houses_count')::int, 0) - 4));
        v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' construiu hotel em ' || v_square.name || ' por ' || v_build_cost);
    ELSE
        v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], jsonb_build_object('invested', false, 'houses', v_houses + 1, 'hotel', false));
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'houses_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'houses_count')::int, 0) + 1));
        v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' construiu casa em ' || v_square.name || ' por ' || v_build_cost);
    END IF;

    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'new_balance', v_money - v_build_cost);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: VENDER CASA (sell_house)
-- ========================================
CREATE OR REPLACE FUNCTION sell_house(p_code TEXT, p_player_id UUID, p_property_idx INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_owner_id TEXT;
    v_cur_player RECORD;
    v_square RECORD;
    v_iv JSONB;
    v_group_id TEXT;
    v_build_cost INT;
    v_refund INT;
    v_houses INT;
    v_has_hotel BOOLEAN;
    v_house_counts INT[];
    v_min_houses INT;
    v_max_houses INT;
    v_current_houses INT;
    v_patch JSONB := '{"pl":{},"iv":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'iv', COALESCE(v_data->'iv', '{}'::jsonb));
    IF v_data->>'st' <> 'play' THEN RAISE EXCEPTION 'game_not_playing' USING ERRCODE = 'P0009'; END IF;

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    IF NOT (v_data->'ow' ? p_property_idx::text) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');
    IF v_owner_id IS NULL OR v_owner_id <> v_cur_pid THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_group_id := v_square.group_id;
    v_build_cost := v_square.build_cost;
    v_refund := v_build_cost / 2;

    v_iv := v_data->'iv'->p_property_idx::text;
    v_houses := COALESCE((v_iv->>'houses')::int, 0);
    v_has_hotel := COALESCE((v_iv->>'hotel')::bool, FALSE);
    IF NOT v_has_hotel AND v_houses = 0 THEN RAISE EXCEPTION 'nothing_to_sell' USING ERRCODE = 'P0028'; END IF;

    -- Venda uniforme
    v_house_counts := ARRAY(
        SELECT COALESCE((v_data->'iv'->o.k->>'houses')::int, 0) + CASE WHEN COALESCE((v_data->'iv'->o.k->>'hotel')::bool, FALSE) THEN 5 ELSE 0 END
        FROM jsonb_each(v_data->'ow') o(k, v)
        JOIN board_squares bs ON bs.position = (o.k)::int
        WHERE NULLIF(v #>> '{}', '') = v_owner_id AND bs.group_id = v_group_id
        ORDER BY bs.position
    );
    v_current_houses := v_houses + CASE WHEN v_has_hotel THEN 5 ELSE 0 END;
    SELECT min(x), max(x) INTO v_min_houses, v_max_houses FROM unnest(v_house_counts) AS x;
    IF v_current_houses < v_max_houses THEN RAISE EXCEPTION 'uneven_build' USING ERRCODE = 'P0027'; END IF;

    -- Vender
    IF v_has_hotel THEN
        v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], '{"invested":false,"houses":4,"hotel":false}');
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'hotels_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'hotels_count')::int, 0) - 1));
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'houses_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'houses_count')::int, 0) + 4));
        v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' vendeu hotel em ' || v_square.name || ' por ' || v_refund);
    ELSE
        v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], jsonb_build_object('invested', false, 'houses', v_houses - 1, 'hotel', false));
        v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'houses_count'], to_jsonb(COALESCE((v_data->'pl'->v_cur_pid->>'houses_count')::int, 0) - 1));
        v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' vendeu casa em ' || v_square.name || ' por ' || v_refund);
    END IF;

    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb((v_data->'pl'->v_cur_pid->>'m')::int + v_refund));
    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'refund', v_refund);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: HIPOTECAR PROPRIEDADE
-- ========================================
CREATE OR REPLACE FUNCTION mortgage_property(p_code TEXT, p_player_id UUID, p_property_idx INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_owner_id TEXT;
    v_square RECORD;
    v_mortgage_value INT;
    v_money INT;
    v_patch JSONB := '{"pl":{},"iv":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'iv', COALESCE(v_data->'iv', '{}'::jsonb));

    IF NOT (v_data->'ow' ? p_property_idx::text) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');
    IF v_owner_id IS NULL OR NOT _is_player_owner(v_data, p_player_id, v_owner_id) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;

    -- Verificar se é a vez do jogador (ou local)
    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_mortgage_value := v_square.mortgage_value;

    -- Verificar se já hipotecada ou tem construções
    IF (v_data->'iv'->p_property_idx::text->>'mortgaged')::bool THEN RAISE EXCEPTION 'already_mortgaged' USING ERRCODE = 'P0029'; END IF;
    IF (v_data->'iv'->p_property_idx::text->>'houses')::int > 0 OR (v_data->'iv'->p_property_idx::text->>'hotel')::bool THEN
        RAISE EXCEPTION 'sell_buildings_first' USING ERRCODE = 'P0030';
    END IF;

    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;
    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money + v_mortgage_value));
    v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], jsonb_set(v_data->'iv'->p_property_idx::text, '{mortgaged}', 'true'));
    v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' hipotecou ' || v_square.name || ' por ' || v_mortgage_value);

    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'amount', v_mortgage_value, 'new_balance', v_money + v_mortgage_value);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: RESGATAR HIPOTECA
-- ========================================
CREATE OR REPLACE FUNCTION unmortgage_property(p_code TEXT, p_player_id UUID, p_property_idx INT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_cur_pid TEXT;
    v_owner_id TEXT;
    v_square RECORD;
    v_cost INT;
    v_money INT;
    v_patch JSONB := '{"pl":{},"iv":{}}';
    v_lg JSONB := '[]';
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl', 'iv', COALESCE(v_data->'iv', '{}'::jsonb));

    IF NOT (v_data->'ow' ? p_property_idx::text) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;
    v_owner_id := NULLIF(v_data->'ow'->>p_property_idx::text, '');
    IF v_owner_id IS NULL OR NOT _is_player_owner(v_data, p_player_id, v_owner_id) THEN RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0016'; END IF;

    v_cur_pid := v_data->'ord'->>(v_data->>'t')::int;
    IF NOT _is_player_owner(v_data, p_player_id, v_cur_pid) THEN
        RAISE EXCEPTION 'not_your_turn' USING ERRCODE = 'P0010';
    END IF;

    IF NOT (v_data->'iv'->p_property_idx::text->>'mortgaged')::bool THEN RAISE EXCEPTION 'not_mortgaged' USING ERRCODE = 'P0031'; END IF;

    SELECT * INTO v_square FROM board_squares WHERE position = p_property_idx;
    v_cost := round(v_square.mortgage_value * 1.1);

    v_money := (v_data->'pl'->v_cur_pid->>'m')::int;
    IF v_money < v_cost THEN RAISE EXCEPTION 'insufficient_funds' USING ERRCODE = 'P0015'; END IF;

    v_patch := jsonb_set(v_patch, ARRAY['pl', v_cur_pid, 'm'], to_jsonb(v_money - v_cost));
    v_patch := jsonb_set(v_patch, ARRAY['iv', p_property_idx::text], jsonb_set(v_data->'iv'->p_property_idx::text, '{mortgaged}', 'false'));
    v_lg := v_lg || to_jsonb((v_data->'pl'->v_cur_pid->>'n') || ' resgatou ' || v_square.name || ' da hipoteca por ' || v_cost);

    v_patch := v_patch || jsonb_build_object('lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true, 'cost', v_cost, 'new_balance', v_money - v_cost);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- ========================================
-- RPC: DECLARAR FALÊNCIA
-- ========================================
CREATE OR REPLACE FUNCTION declare_bankruptcy(p_code TEXT, p_player_id UUID, p_creditor_id TEXT)
RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_data JSONB;
    v_patch JSONB := '{"pl":{}}';
    v_ow JSONB := '{}';
    v_iv JSONB := '{}';
    v_pl JSONB;
    v_lg JSONB := '[]';
    v_alive_count INT;
    v_new_t INT;
    v_key TEXT;
    i INT;
BEGIN
    PERFORM public._assert_authenticated_actor(p_player_id);
    v_room := _lock_room(p_code);
    v_data := v_room.data;
    v_patch := jsonb_build_object('pl', v_data->'pl');
    v_ow := COALESCE(v_data->'ow', '{}'::jsonb);
    v_iv := COALESCE(v_data->'iv', '{}'::jsonb);

    IF NOT (v_data->'pl' ? p_player_id::text) THEN RAISE EXCEPTION 'player_not_found' USING ERRCODE = 'P0011'; END IF;

    -- Eliminar
    v_patch := jsonb_set(v_patch, ARRAY['pl', p_player_id::text, 'a'], '0');
    v_patch := jsonb_set(v_patch, ARRAY['pl', p_player_id::text, 'm'], '0');

    -- Bens ao creditor ou banco
    FOR v_key IN SELECT * FROM jsonb_object_keys(v_data->'ow')
    LOOP
        IF NULLIF(v_data->'ow'->>v_key, '') = p_player_id::text THEN
            IF p_creditor_id IS NOT NULL AND (v_data->'pl' ? p_creditor_id) THEN
                v_ow := v_ow || jsonb_build_object(v_key, p_creditor_id);
            ELSE
                v_ow := v_ow || jsonb_build_object(v_key, '');
            END IF;
        END IF;
    END LOOP;

    v_lg := v_lg || to_jsonb((v_data->'pl'->p_player_id::text->>'n') || ' faliu.');

    -- Verificar fim de jogo após marcar o jogador como eliminado
    v_pl := jsonb_merge_recursive(v_data->'pl', v_patch->'pl');
    v_alive_count := 0;
    FOR i IN 0..jsonb_array_length(v_data->'ord')-1 LOOP
        IF COALESCE((v_pl->(v_data->'ord'->>i)->>'a')::int, 0) = 1 THEN
            v_alive_count := v_alive_count + 1;
        END IF;
    END LOOP;

    IF v_alive_count < 2 THEN
        v_patch := v_patch || jsonb_build_object('st', 'over', 'win', '');
    ELSIF (v_data->'ord'->>(v_data->>'t')::int) = p_player_id::text THEN
        v_new_t := _next_alive_player(v_data->'ord', v_pl, (v_data->>'t')::int);
        v_patch := v_patch || jsonb_build_object('t', v_new_t, 'ph', 'roll');
    END IF;

    v_patch := v_patch || jsonb_build_object('ow', v_ow, 'iv', v_iv, 'lg', (v_lg || v_data->'lg'), 'ts', extract(epoch FROM NOW()) * 1000);
    PERFORM merge_room_data(v_room.code, v_patch, v_room.version);
    RETURN jsonb_build_object('success', true);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

-- Segurança: clientes não podem alterar JSONB da sala diretamente.
REVOKE ALL ON FUNCTION public.merge_room_data(TEXT, JSONB, BIGINT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.jsonb_merge_recursive(JSONB, JSONB) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._assert_authenticated_actor(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._lock_room(TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._is_player_owner(JSONB, UUID, TEXT) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._next_alive_player(JSONB, JSONB, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public._calculate_rent(JSONB, INTEGER) FROM PUBLIC, anon, authenticated;

-- RPCs de sala definidas no primeiro SQL.
REVOKE ALL ON FUNCTION public.create_room(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.join_room(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.leave_room(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_room_config(TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_local_player(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_game(TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.restart_game(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_room(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_room(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_room(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_room_config(TEXT, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_local_player(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_game(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.restart_game(TEXT) TO authenticated;

-- RPCs de partida.
REVOKE ALL ON FUNCTION public.roll_dice(TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.buy_property(TEXT, UUID, BOOLEAN) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.invest_property(TEXT, UUID, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.set_rent(TEXT, UUID, INTEGER, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.skip_turn(TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.kick_player(TEXT, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.leave_jail(TEXT, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.build_house(TEXT, UUID, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.sell_house(TEXT, UUID, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.mortgage_property(TEXT, UUID, INTEGER) FROM PUBLIC, anon;a
REVOKE ALL ON FUNCTION public.unmortgage_property(TEXT, UUID, INTEGER) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.declare_bankruptcy(TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.roll_dice(TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.buy_property(TEXT, UUID, BOOLEAN) TO authenticated;
GRANT EXECUTE ON FUNCTION public.invest_property(TEXT, UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_rent(TEXT, UUID, INTEGER, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.skip_turn(TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.kick_player(TEXT, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_jail(TEXT, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.build_house(TEXT, UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.sell_house(TEXT, UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.mortgage_property(TEXT, UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unmortgage_property(TEXT, UUID, INTEGER) TO authenticated;
GRANT EXECUTE ON FUNCTION public.declare_bankruptcy(TEXT, UUID, TEXT) TO authenticated;
