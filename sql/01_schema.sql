-- ========================================
-- BANCO IMOBILIÁRIO - SCHEMA SUPABASE
-- Execute no SQL Editor do Supabase
-- ========================================

-- Extensões necessárias
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ========================================
-- TABELA: PERFIS (profiles)
-- ========================================
CREATE TABLE profiles (
    id UUID PRIMARY KEY REFERENCES auth.users ON DELETE CASCADE,
    nick TEXT NOT NULL CHECK (char_length(nick) BETWEEN 2 AND 14),
    is_admin BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Verifica administrador sem provocar recursão nas políticas de profiles.
CREATE OR REPLACE FUNCTION is_admin()
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.profiles
        WHERE id = auth.uid() AND is_admin = TRUE
    );
$$;

-- Usuário vê e edita próprio perfil
CREATE POLICY "profiles_self_select" ON profiles
    FOR SELECT USING (id = auth.uid());
CREATE POLICY "profiles_self_update" ON profiles
    FOR UPDATE USING (id = auth.uid()) WITH CHECK (id = auth.uid());
-- Inserção via trigger ou RPC
CREATE POLICY "profiles_self_insert" ON profiles
    FOR INSERT WITH CHECK (id = auth.uid());

-- Admins veem todos
CREATE POLICY "profiles_admin_select" ON profiles
    FOR SELECT USING (public.is_admin());

-- Trigger para criar perfil no cadastro
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO profiles (id, nick)
    VALUES (NEW.id, 'Jogador' || substr(NEW.id::text, 1, 6))
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- ========================================
-- TABELA: SALAS (rooms)
-- ========================================
CREATE TABLE rooms (
    code TEXT PRIMARY KEY CHECK (code ~ '^[A-Z0-9]{4,8}$'),
    host UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    data JSONB NOT NULL,
    version BIGINT NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE rooms ENABLE ROW LEVEL SECURITY;

-- Membros da sala veem a sala (verifica se uid está em data->pl)
CREATE POLICY "rooms_member_select" ON rooms
    FOR SELECT USING (
        auth.uid() = host
        OR EXISTS (
            SELECT 1
            FROM jsonb_object_keys(data->'pl') AS player_keys(player_id)
            WHERE player_keys.player_id = auth.uid()::text
        )
        OR public.is_admin()
    );

-- Ninguém faz UPDATE/DELETE direto - só via RPC
CREATE POLICY "rooms_no_direct_write" ON rooms
    FOR ALL USING (false) WITH CHECK (false);

-- Índice para buscas de admin
CREATE INDEX idx_rooms_host ON rooms(host);
CREATE INDEX idx_rooms_updated ON rooms(updated_at DESC);

-- Trigger updated_at
CREATE OR REPLACE FUNCTION update_rooms_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_rooms_updated_at ON rooms;
CREATE TRIGGER trigger_rooms_updated_at
    BEFORE UPDATE ON rooms
    FOR EACH ROW EXECUTE FUNCTION update_rooms_updated_at();

-- ========================================
-- RPC: MERGE RECURSIVO DE JSONB (atômico no servidor)
-- ========================================
-- Regras:
-- - Objetos: merge recursivo
-- - Arrays: substituem por inteiro
-- - null: remove a chave
-- - Retorna nova version
CREATE OR REPLACE FUNCTION merge_room_data(
    p_code TEXT,
    p_patch JSONB,
    p_expected_version BIGINT DEFAULT NULL
) RETURNS JSONB AS $$
DECLARE
    v_room RECORD;
    v_new_data JSONB;
    v_new_version BIGINT;
    v_merged JSONB;
BEGIN
    -- Buscar sala com lock
    SELECT * INTO v_room
    FROM rooms
    WHERE code = p_code
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;

    -- Somente um usuário autenticado que já participa da sala (ou está
    -- entrando nela pelo patch de jogadores) pode alterar os dados.
    IF auth.uid() IS NULL OR NOT (
        (v_room.data->'pl' ? auth.uid()::text)
        OR (COALESCE(p_patch->'pl', '{}'::jsonb) ? auth.uid()::text)
    ) THEN
        RAISE EXCEPTION 'not_room_member' USING ERRCODE = 'P0001';
    END IF;

    -- Verificar versão (optimistic locking)
    IF p_expected_version IS NOT NULL AND v_room.version <> p_expected_version THEN
        RAISE EXCEPTION 'version_conflict' USING ERRCODE = 'P0002';
    END IF;

    -- Função auxiliar de merge recursivo
    v_merged := jsonb_merge_recursive(v_room.data, p_patch);

    -- Atualizar
    UPDATE rooms
    SET data = v_merged,
        version = version + 1
    WHERE code = p_code
    RETURNING data, version INTO v_new_data, v_new_version;

    RETURN jsonb_build_object(
        'data', v_new_data,
        'version', v_new_version,
        'code', p_code
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Função auxiliar de merge recursivo (imutável)
CREATE OR REPLACE FUNCTION jsonb_merge_recursive(target JSONB, patch JSONB)
RETURNS JSONB LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    k TEXT;
    v_target JSONB;
    v_patch JSONB;
    v_result JSONB := target;
BEGIN
    IF patch IS NULL OR jsonb_typeof(patch) <> 'object' THEN
        RETURN COALESCE(patch, target);
    END IF;

    FOR k IN SELECT jsonb_object_keys(patch)
    LOOP
        v_patch := patch->k;
        
        IF v_patch IS NULL OR (jsonb_typeof(v_patch) = 'null') THEN
            -- null remove a chave
            v_result := v_result - k;
        ELSIF jsonb_typeof(v_patch) = 'object' AND jsonb_typeof(v_result->k) = 'object' THEN
            -- Objetos: merge recursivo
            v_result := jsonb_set(v_result, ARRAY[k], jsonb_merge_recursive(v_result->k, v_patch));
        ELSE
            -- Arrays, primitivos, ou tipos diferentes: substitui
            v_result := jsonb_set(v_result, ARRAY[k], v_patch);
        END IF;
    END LOOP;

    RETURN v_result;
END;
$$;

-- ========================================
-- RPC: CRIAR SALA
-- ========================================
CREATE OR REPLACE FUNCTION create_room(p_nick TEXT)
RETURNS JSONB AS $$
DECLARE
    v_code TEXT;
    v_uid UUID := auth.uid();
    v_data JSONB;
    v_room RECORD;
    v_chars TEXT := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
BEGIN
    -- Validar nick
    IF char_length(p_nick) < 2 OR char_length(p_nick) > 14 THEN
        RAISE EXCEPTION 'invalid_nick' USING ERRCODE = 'P0003';
    END IF;

    -- Garantir perfil
    INSERT INTO profiles (id, nick)
    VALUES (v_uid, p_nick)
    ON CONFLICT (id) DO UPDATE SET nick = EXCLUDED.nick;

    -- Gerar código único
    LOOP
        v_code := '';
        FOR i IN 1..6 LOOP
            v_code := v_code || substr(v_chars, floor(random() * 36) + 1, 1);
        END LOOP;
        IF NOT EXISTS (SELECT 1 FROM rooms WHERE code = v_code) THEN
            EXIT;
        END IF;
    END LOOP;

    -- Estado inicial da sala (formato compatível com bi.html)
    v_data := jsonb_build_object(
        'host', v_uid::text,
        'hn', p_nick,
        'st', 'lobby',
        'cfg', jsonb_build_object('money', 15000, 'salary', 2000),
        'pl', jsonb_build_object(v_uid::text, jsonb_build_object(
            'n', p_nick,
            'seat', 0,
            'm', 0,
            'p', 0,
            'a', 1,
            'sk', 0,
            'o', v_uid::text
        )),
        'ord', jsonb_build_array(),
        't', 0,
        'ph', 'roll',
        'ow', jsonb_build_object(),
        'rt', jsonb_build_object(),
        'iv', jsonb_build_object(),
        'lg', jsonb_build_array(),
        'win', '',
        'ev', jsonb_build_object('n', 0, 'a', 1, 'b', 1),
        'ts', extract(epoch FROM NOW()) * 1000
    );

    INSERT INTO rooms (code, host, data)
    VALUES (v_code, v_uid, v_data)
    RETURNING * INTO v_room;

    RETURN jsonb_build_object(
        'code', v_code,
        'data', v_data,
        'version', 0
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: ENTRAR NA SALA
-- ========================================
CREATE OR REPLACE FUNCTION join_room(p_code TEXT)
RETURNS JSONB AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
    v_profile RECORD;
    v_nick TEXT;
    v_seat INT;
    v_pl JSONB;
    v_new_pl JSONB;
BEGIN
    -- Buscar sala
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;

    -- Verificar estado
    IF v_room.data->>'st' <> 'lobby' THEN
        RAISE EXCEPTION 'game_already_started' USING ERRCODE = 'P0004';
    END IF;

    -- Verificar se já está na sala
    IF v_room.data->'pl' ? v_uid::text THEN
        RETURN jsonb_build_object('code', v_room.code, 'data', v_room.data, 'version', v_room.version);
    END IF;

    -- Buscar nick do perfil
    SELECT nick INTO v_nick FROM profiles WHERE id = v_uid;
    IF v_nick IS NULL THEN
        RAISE EXCEPTION 'nick_not_set' USING ERRCODE = 'P0005';
    END IF;

    -- Contar jogadores e achar próximo seat
    v_pl := v_room.data->'pl';
    SELECT COALESCE(MAX((v_pl->k->>'seat')::int), -1) + 1 INTO v_seat
    FROM jsonb_object_keys(v_pl) k;

    IF v_seat >= 6 THEN
        RAISE EXCEPTION 'room_full' USING ERRCODE = 'P0006';
    END IF;

    -- Adicionar jogador
    v_new_pl := v_pl || jsonb_build_object(v_uid::text, jsonb_build_object(
        'n', v_nick,
        'seat', v_seat,
        'm', 0,
        'p', 0,
        'a', 1,
        'sk', 0,
        'o', v_uid::text
    ));

    -- Atualizar via merge (incrementa version)
    PERFORM merge_room_data(v_room.code, jsonb_build_object('pl', v_new_pl), v_room.version);

    -- Retornar estado atualizado
    SELECT * INTO v_room FROM rooms WHERE code = v_room.code;
    RETURN jsonb_build_object('code', v_room.code, 'data', v_room.data, 'version', v_room.version);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: SAIR DA SALA
-- ========================================
CREATE OR REPLACE FUNCTION leave_room(p_code TEXT)
RETURNS VOID AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
    v_pl JSONB;
    v_is_host BOOLEAN;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;

    v_is_host := (v_room.host = v_uid);
    v_pl := v_room.data->'pl';

    IF v_is_host THEN
        -- Host encerra a sala
        DELETE FROM rooms WHERE code = v_room.code;
    ELSE
        -- Jogador sai: remove do pl
        v_pl := v_pl - v_uid::text;
        PERFORM merge_room_data(v_room.code, jsonb_build_object('pl', v_pl), v_room.version);
    END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: CONFIGURAR SALA (só host)
-- ========================================
CREATE OR REPLACE FUNCTION set_room_config(p_code TEXT, p_money INT, p_salary INT)
RETURNS JSONB AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;
    IF v_room.data->>'st' <> 'lobby' THEN
        RAISE EXCEPTION 'game_already_started' USING ERRCODE = 'P0004';
    END IF;

    PERFORM merge_room_data(v_room.code, jsonb_build_object(
        'cfg', jsonb_build_object('money', p_money, 'salary', p_salary)
    ), v_room.version);

    SELECT * INTO v_room FROM rooms WHERE code = v_room.code;
    RETURN jsonb_build_object('data', v_room.data, 'version', v_room.version);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: ADICIONAR JOGADOR LOCAL (só host)
-- ========================================
CREATE OR REPLACE FUNCTION add_local_player(p_code TEXT, p_nick TEXT)
RETURNS JSONB AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
    v_pl JSONB;
    v_seat INT;
    v_local_id TEXT;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;
    IF v_room.data->>'st' <> 'lobby' THEN
        RAISE EXCEPTION 'game_already_started' USING ERRCODE = 'P0004';
    END IF;

    v_pl := v_room.data->'pl';
    SELECT COALESCE(MAX((v_pl->k->>'seat')::int), -1) + 1 INTO v_seat
    FROM jsonb_object_keys(v_pl) k;

    IF v_seat >= 6 THEN
        RAISE EXCEPTION 'room_full' USING ERRCODE = 'P0006';
    END IF;

    v_local_id := 'L' || substr(md5(random()::text || clock_timestamp()::text), 1, 8);

    v_pl := v_pl || jsonb_build_object(v_local_id, jsonb_build_object(
        'n', p_nick,
        'seat', v_seat,
        'm', 0,
        'p', 0,
        'a', 1,
        'sk', 0,
        'o', v_uid::text
    ));

    PERFORM merge_room_data(v_room.code, jsonb_build_object('pl', v_pl), v_room.version);

    SELECT * INTO v_room FROM rooms WHERE code = v_room.code;
    RETURN jsonb_build_object('data', v_room.data, 'version', v_room.version);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: INICIAR PARTIDA (só host)
-- ========================================
CREATE OR REPLACE FUNCTION start_game(p_code TEXT)
RETURNS JSONB AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
    v_pl JSONB;
    v_ord JSONB;
    v_new_data JSONB;
    v_key TEXT;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;
    IF v_room.data->>'st' <> 'lobby' THEN
        RAISE EXCEPTION 'game_already_started' USING ERRCODE = 'P0004';
    END IF;

    v_pl := v_room.data->'pl';
    -- Filtrar jogadores ativos e ordenar por seat
    v_ord := (
        SELECT jsonb_agg(k ORDER BY (v_pl->k->>'seat')::int)
        FROM jsonb_object_keys(v_pl) k
        WHERE (v_pl->k->>'a')::int = 1
    );

    IF jsonb_array_length(v_ord) < 2 THEN
        RAISE EXCEPTION 'need_two_players' USING ERRCODE = 'P0008';
    END IF;

    -- Resetar estado dos jogadores para início de jogo
    v_new_data := v_room.data;
    v_new_data := jsonb_set(v_new_data, '{st}', '"play"');
    v_new_data := jsonb_set(v_new_data, '{ord}', v_ord);
    v_new_data := jsonb_set(v_new_data, '{t}', '0');
    v_new_data := jsonb_set(v_new_data, '{ph}', '"roll"');
    v_new_data := jsonb_set(v_new_data, '{ow}', '{}');
    v_new_data := jsonb_set(v_new_data, '{rt}', '{}');
    v_new_data := jsonb_set(v_new_data, '{iv}', '{}');
    v_new_data := jsonb_set(v_new_data, '{lg}', '[]');
    v_new_data := jsonb_set(v_new_data, '{win}', '""');
    v_new_data := jsonb_set(v_new_data, '{ev}', jsonb_build_object('n', 0, 'a', 1, 'b', 1));
    v_new_data := jsonb_set(v_new_data, '{ts}', to_jsonb(extract(epoch FROM NOW()) * 1000));

    -- Resetar dinheiro/posição dos jogadores
    FOR v_key IN SELECT * FROM jsonb_object_keys(v_pl)
    LOOP
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'm'], to_jsonb((v_room.data->'cfg'->>'money')::int));
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'p'], '0');
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'a'], '1');
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'sk'], '0');
    END LOOP;

    UPDATE rooms
    SET data = v_new_data,
        version = version + 1
    WHERE code = v_room.code
    RETURNING data, version INTO v_new_data, v_room.version;

    RETURN jsonb_build_object('data', v_new_data, 'version', v_room.version);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- RPC: REINICIAR PARTIDA (só host)
-- ========================================
CREATE OR REPLACE FUNCTION restart_game(p_code TEXT)
RETURNS JSONB AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_room RECORD;
    v_pl JSONB;
    v_ord JSONB;
    v_new_data JSONB;
    v_key TEXT;
BEGIN
    SELECT * INTO v_room FROM rooms WHERE code = upper(p_code);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'room_not_found' USING ERRCODE = 'P0001';
    END IF;
    IF v_room.host <> v_uid THEN
        RAISE EXCEPTION 'not_host' USING ERRCODE = 'P0007';
    END IF;

    v_pl := v_room.data->'pl';
    v_ord := (
        SELECT jsonb_agg(k ORDER BY (v_pl->k->>'seat')::int)
        FROM jsonb_object_keys(v_pl) k
        WHERE (v_pl->k->>'a')::int = 1
    );

    v_new_data := v_room.data;
    v_new_data := jsonb_set(v_new_data, '{st}', '"play"');
    v_new_data := jsonb_set(v_new_data, '{ord}', v_ord);
    v_new_data := jsonb_set(v_new_data, '{t}', '0');
    v_new_data := jsonb_set(v_new_data, '{ph}', '"roll"');
    v_new_data := jsonb_set(v_new_data, '{ow}', '{}');
    v_new_data := jsonb_set(v_new_data, '{rt}', '{}');
    v_new_data := jsonb_set(v_new_data, '{iv}', '{}');
    v_new_data := jsonb_set(v_new_data, '{lg}', '[]');
    v_new_data := jsonb_set(v_new_data, '{win}', '""');
    v_new_data := jsonb_set(v_new_data, '{ev}', jsonb_build_object('n', 0, 'a', 1, 'b', 1));
    v_new_data := jsonb_set(v_new_data, '{ts}', to_jsonb(extract(epoch FROM NOW()) * 1000));

    FOR v_key IN SELECT * FROM jsonb_object_keys(v_pl)
    LOOP
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'm'], to_jsonb((v_room.data->'cfg'->>'money')::int));
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'p'], '0');
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'a'], '1');
        v_new_data := jsonb_set(v_new_data, ARRAY['pl', v_key, 'sk'], '0');
    END LOOP;

    UPDATE rooms
    SET data = v_new_data,
        version = version + 1
    WHERE code = v_room.code
    RETURNING data, version INTO v_new_data, v_room.version;

    RETURN jsonb_build_object('data', v_new_data, 'version', v_room.version);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ========================================
-- HABILITAR REALTIME NA TABELA rooms
-- ========================================
-- Execute no painel do Supabase: Database > Replication > Ativar para tabela rooms
-- Ou via SQL (requer superuser, fazer no Dashboard):
-- ALTER PUBLICATION supabase_realtime ADD TABLE rooms;