/**
 * supabaseDB() - Adaptador Supabase compatível com mockDB()
 * Interface:
 *   DB.doc('rooms/CODIGO').get() -> {exists, data(), id}
 *   .set(obj), .update(patch), .delete()
 *   .onSnapshot(callback, onError) -> fn para cancelar
 *   DB.collection('rooms').onSnapshot(callback) -> {docs:[{id, data()}]}
 */

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { SUPABASE_CONFIG } from './config.js';

let supabase = null;
let currentUser = null;
let authInitialized = false;
let roomsChannel = null;
let roomsCallbacks = new Set();

function getSupabase() {
    if (!supabase) {
        if (!SUPABASE_CONFIG.url || !SUPABASE_CONFIG.anonKey) {
            throw new Error('Supabase não configurado. Preencha js/config.local.js');
        }
        supabase = createClient(SUPABASE_CONFIG.url, SUPABASE_CONFIG.anonKey, {
            auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true },
            realtime: { params: { eventsPerSecond: 10 } }
        });
    }
    return supabase;
}

async function initAuth() {
    if (authInitialized) return currentUser;
    const client = getSupabase();
    const { data: { session } } = await client.auth.getSession();
    if (session) {
        currentUser = session.user;
    } else {
        const { data, error } = await client.auth.signInAnonymously();
        if (error) throw new Error('Falha na autenticação anônima: ' + error.message);
        currentUser = data.user;
    }
    authInitialized = true;
    client.auth.onAuthStateChange((event, session) => {
        if (event === 'SIGNED_OUT' || event === 'USER_DELETED') {
            currentUser = null;
            authInitialized = false;
        } else if (session) {
            currentUser = session.user;
        }
    });
    return currentUser;
}

function getCurrentUser() {
    return currentUser;
}

function getCurrentUserId() {
    return currentUser?.id || null;
}

function isAuthenticated() {
    return !!currentUser;
}

function deepClone(obj) {
    return JSON.parse(JSON.stringify(obj));
}

function mergeRecursive(target, patch) {
    if (patch === null || typeof patch !== 'object') return patch;
    if (Array.isArray(patch)) return deepClone(patch);
    const result = deepClone(target || {});
    for (const k of Object.keys(patch)) {
        const v = patch[k];
        if (v === null || (typeof v === 'object' && !Array.isArray(v) && v !== null && Object.keys(v).length === 0 && v.constructor === Object)) {
            delete result[k];
        } else if (v !== null && typeof v === 'object' && !Array.isArray(v) && result[k] && typeof result[k] === 'object' && !Array.isArray(result[k])) {
            result[k] = mergeRecursive(result[k], v);
        } else {
            result[k] = deepClone(v);
        }
    }
    return result;
}

function docToSnap(code, row) {
    return {
        id: code,
        exists: !!row,
        data: () => row?.data || null,
        version: row?.version || 0
    };
}

export function supabaseDB() {
    const client = getSupabase();

    return {
        doc: (path) => {
            const [collection, code] = path.split('/');
            if (collection !== 'rooms') throw new Error('Coleção suportada: rooms');

            return {
                get: async () => {
                    const { data, error } = await client
                        .from('rooms')
                        .select('data, version')
                        .eq('code', code)
                        .single();
                    if (error && error.code !== 'PGRST116') throw error;
                    return docToSnap(code, data);
                },

                set: async (obj) => {
                    const { error } = await client
                        .from('rooms')
                        .upsert({ code, data: obj, version: 0 }, { onConflict: 'code' });
                    if (error) throw error;
                    return docToSnap(code, { data: obj, version: 0 });
                },

                update: async (patch) => {
                    const { data, error } = await client.rpc('merge_room_data', {
                        p_code: code,
                        p_patch: patch
                    });
                    if (error) {
                        if (error.code === 'P0001') throw new Error('room_not_found');
                        if (error.code === 'P0002') throw new Error('version_conflict');
                        throw error;
                    }
                    return docToSnap(code, { data: data.data, version: data.version });
                },

                delete: async () => {
                    const { error } = await client.from('rooms').delete().eq('code', code);
                    if (error) throw error;
                    return docToSnap(code, null);
                },

                onSnapshot: (callback, onError) => {
                    let cancelled = false;
                    let channel = null;

                    const reportError = (error) => {
                        if (cancelled) return;
                        console.error(`Erro ao acompanhar a sala ${code}:`, error);
                        if (onError) onError(error instanceof Error ? error : new Error(String(error)));
                    };

                    const subscribe = async () => {
                        try {
                            // Carrega o estado inicial e não esconde erros de RLS/permissão.
                            const { data: row, error: fetchError } = await client
                                .from('rooms')
                                .select('data, version')
                                .eq('code', code)
                                .maybeSingle();
                            if (fetchError) throw fetchError;
                            if (cancelled) return;
                            if (!row) throw new Error('Sala não encontrada. Confira o código e se a função join_room foi executada.');
                            callback(docToSnap(code, row));

                            // Escuta atualizações da sala. Mantém o canal para poder removê-lo ao sair.
                            channel = client.channel(`room:${code}`);
                            channel.on('postgres_changes', {
                                event: '*',
                                schema: 'public',
                                table: 'rooms',
                                filter: `code=eq.${code}`
                            }, (payload) => {
                                if (cancelled) return;
                                if (payload.eventType === 'DELETE') callback(docToSnap(code, null));
                                else if (payload.new) callback(docToSnap(code, payload.new));
                            });

                            channel.subscribe((status, error) => {
                                if (cancelled) return;
                                if (status === 'CHANNEL_ERROR' || status === 'TIMED_OUT') {
                                    reportError(error || new Error(`Realtime retornou ${status}. Verifique Database > Replication e as políticas SELECT da tabela rooms.`));
                                } else if (status === 'CLOSED') {
                                    reportError(new Error('Canal Realtime fechado inesperadamente.'));
                                }
                            });
                        } catch (error) {
                            reportError(error);
                        }
                    };

                    subscribe();
                    return () => {
                        cancelled = true;
                        if (channel) client.removeChannel(channel);
                    };
                }
            };
        },

        collection: (collection) => {
            if (collection !== 'rooms') throw new Error('Coleção suportada: rooms');
            return {
                onSnapshot: (callback) => {
                    let cancelled = false;

                    const subscribe = async () => {
                        try {
                            // Fetch inicial
                            const { data: rows } = await client
                                .from('rooms')
                                .select('code, data, version')
                                .order('updated_at', { ascending: false });
                            if (!cancelled) {
                                callback({
                                    docs: (rows || []).map(r => docToSnap(r.code, r))
                                });
                            }

                            // Escutar todas as salas (para admin)
                            const channel = client.channel('rooms:all', {
                                config: { broadcast: { self: true }, presence: { key: getCurrentUserId() } }
                            });

                            channel.on('postgres_changes', {
                                event: '*',
                                schema: 'public',
                                table: 'rooms'
                            }, async () => {
                                if (cancelled) return;
                                const { data: rows } = await client
                                    .from('rooms')
                                    .select('code, data, version')
                                    .order('updated_at', { ascending: false });
                                if (!cancelled) {
                                    callback({
                                        docs: (rows || []).map(r => docToSnap(r.code, r))
                                    });
                                }
                            });

                            await new Promise((resolve, reject) => {
                                channel.subscribe((status) => {
                                    if (status === 'SUBSCRIBED') resolve();
                                    else if (status === 'CHANNEL_ERROR' || status === 'CLOSED') reject(new Error(status));
                                });
                            });

                            return () => {
                                cancelled = true;
                                client.removeChannel(channel);
                            };
                        } catch (e) {
                            console.error('rooms collection snapshot error:', e);
                        }
                    };

                    subscribe();
                    return () => { cancelled = true; };
                }
            };
        }
    };
}

export async function signInWithGoogle() {
    const client = getSupabase();
    const { error } = await client.auth.signInWithOAuth({
        provider: 'google',
        options: {
            redirectTo: `${window.location.origin}${window.location.pathname}`,
            queryParams: { access_type: 'offline', prompt: 'consent' }
        }
    });
    if (error) throw error;
}

export async function signInAnonymously() {
    const client = getSupabase();
    const { data, error } = await client.auth.signInAnonymously();
    if (error) throw error;
    return data.user;
}

export async function signOut() {
    const client = getSupabase();
    await client.auth.signOut();
    currentUser = null;
    authInitialized = false;
}

export async function getOrCreateProfile(nick) {
    const uid = getCurrentUserId();
    if (!uid) throw new Error('Não autenticado');
    const client = getSupabase();

    const { data: existing, error: selectError } = await client
        .from('profiles')
        .select('*')
        .eq('id', uid)
        .maybeSingle();
    if (selectError) throw selectError;
    if (existing) return existing;

    if (!nick || nick.length < 2 || nick.length > 14) {
        throw new Error('Apelido deve ter 2 a 14 letras');
    }
    const { data, error } = await client
        .from('profiles')
        .insert({ id: uid, nick })
        .select('*')
        .single();
    if (error) throw error;
    return data;
}

export async function updateProfileNick(nick) {
    return updateProfileDetails({ nick });
}

export async function updateProfileDetails(details = {}) {
    const uid = getCurrentUserId();
    if (!uid) throw new Error('Não autenticado');
    const patch = {};
    if (details.nick !== undefined) {
        const nick = String(details.nick || '').trim();
        if (nick.length < 2 || nick.length > 14) throw new Error('Nome/apelido deve ter 2 a 14 caracteres');
        patch.nick = nick;
    }
    if (details.gender !== undefined) patch.gender = details.gender || null;
    if (details.age !== undefined) patch.age = details.age === '' ? null : details.age;
    if (details.city !== undefined) patch.city = String(details.city || '').trim() || null;
    if (details.bio !== undefined) patch.bio = String(details.bio || '').trim() || null;
    if (details.avatar_url !== undefined) patch.avatar_url = details.avatar_url || null;
    if (!Object.keys(patch).length) return;
    const { error } = await getSupabase().from('profiles').update(patch).eq('id', uid);
    if (error) throw error;
}

export async function uploadProfileAvatar(file) {
    const uid = getCurrentUserId();
    if (!uid) throw new Error('Não autenticado');
    if (!file || !['image/jpeg', 'image/png', 'image/webp'].includes(file.type)) {
        throw new Error('Formato de foto inválido. Use JPG, PNG ou WebP.');
    }
    if (file.size > 3 * 1024 * 1024) throw new Error('A foto deve ter no máximo 3 MB.');
    const client = getSupabase();
    const { error } = await client.storage.from('avatars').upload(`${uid}/avatar`, file, {
        upsert: true,
        contentType: file.type,
        cacheControl: '3600'
    });
    if (error) throw error;
    const { data } = client.storage.from('avatars').getPublicUrl(`${uid}/avatar`);
    return data.publicUrl + `?v=${Date.now()}`;
}

/* ===== RPCs DE JOGO (Fase 3) ===== */
export async function rpcRollDice(code, playerId) {
    const client = getSupabase();
    const { data, error } = await client.rpc('roll_dice', { p_code: code, p_player_id: playerId });
    if (error) throw error;
    return data;
}

export async function rpcBuyProperty(code, playerId, yes) {
    const client = getSupabase();
    const { data, error } = await client.rpc('buy_property', { p_code: code, p_player_id: playerId, p_yes: yes });
    if (error) throw error;
    return data;
}

export async function rpcInvestProperty(code, playerId, propertyIdx) {
    const client = getSupabase();
    const { data, error } = await client.rpc('invest_property', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx });
    if (error) throw error;
    return data;
}

export async function rpcSetRent(code, playerId, propertyIdx, rent) {
    const client = getSupabase();
    const { data, error } = await client.rpc('set_rent', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx, p_rent: rent });
    if (error) throw error;
    return data;
}

export async function rpcSkipTurn(code, playerId) {
    const client = getSupabase();
    const { data, error } = await client.rpc('skip_turn', { p_code: code, p_player_id: playerId });
    if (error) throw error;
    return data;
}

export async function rpcKickPlayer(code, hostId, targetPlayerId) {
    const client = getSupabase();
    const { data, error } = await client.rpc('kick_player', { p_code: code, p_host_id: hostId, p_target_player_id: targetPlayerId });
    if (error) throw error;
    return data;
}

export async function rpcLeaveJail(code, playerId, method) {
    const client = getSupabase();
    const { data, error } = await client.rpc('leave_jail', { p_code: code, p_player_id: playerId, p_method: method });
    if (error) throw error;
    return data;
}

export async function rpcBuildHouse(code, playerId, propertyIdx) {
    const client = getSupabase();
    const { data, error } = await client.rpc('build_house', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx });
    if (error) throw error;
    return data;
}

export async function rpcSellHouse(code, playerId, propertyIdx) {
    const client = getSupabase();
    const { data, error } = await client.rpc('sell_house', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx });
    if (error) throw error;
    return data;
}

export async function rpcMortgageProperty(code, playerId, propertyIdx) {
    const client = getSupabase();
    const { data, error } = await client.rpc('mortgage_property', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx });
    if (error) throw error;
    return data;
}

export async function rpcUnmortgageProperty(code, playerId, propertyIdx) {
    const client = getSupabase();
    const { data, error } = await client.rpc('unmortgage_property', { p_code: code, p_player_id: playerId, p_property_idx: propertyIdx });
    if (error) throw error;
    return data;
}

export async function rpcDeclareBankruptcy(code, playerId, creditorId) {
    const client = getSupabase();
    const { data, error } = await client.rpc('declare_bankruptcy', { p_code: code, p_player_id: playerId, p_creditor_id: creditorId });
    if (error) throw error;
    return data;
}

export async function rpcCreateRoom(nick) {
    const client = getSupabase();
    const { data, error } = await client.rpc('create_room', { p_nick: nick });
    if (error) throw error;
    return data;
}

export async function rpcJoinRoom(code) {
    const client = getSupabase();
    const { data, error } = await client.rpc('join_room', { p_code: code });
    if (error) throw error;
    return data;
}

export async function rpcLeaveRoom(code) {
    const client = getSupabase();
    const { data, error } = await client.rpc('leave_room', { p_code: code });
    if (error) throw error;
    return data;
}

export async function rpcSetRoomConfig(code, money, salary) {
    const client = getSupabase();
    const { data, error } = await client.rpc('set_room_config', { p_code: code, p_money: money, p_salary: salary });
    if (error) throw error;
    return data;
}

export async function rpcAddLocalPlayer(code, nick) {
    const client = getSupabase();
    const { data, error } = await client.rpc('add_local_player', { p_code: code, p_nick: nick });
    if (error) throw error;
    return data;
}

export async function rpcStartGame(code) {
    const client = getSupabase();
    const { data, error } = await client.rpc('start_game', { p_code: code });
    if (error) throw error;
    return data;
}

export async function rpcRestartGame(code) {
    const client = getSupabase();
    const { data, error } = await client.rpc('restart_game', { p_code: code });
    if (error) throw error;
    return data;
}

export { getSupabase, initAuth, getCurrentUser, getCurrentUserId, isAuthenticated, deepClone, mergeRecursive, docToSnap };

export default {
    supabaseDB,
    signInWithGoogle,
    signInAnonymously,
    signOut,
    getOrCreateProfile,
    updateProfileNick,
    updateProfileDetails,
    uploadProfileAvatar,
    initAuth,
    getCurrentUser,
    getCurrentUserId,
    isAuthenticated,
    rpcRollDice,
    rpcBuyProperty,
    rpcInvestProperty,
    rpcSetRent,
    rpcSkipTurn,
    rpcKickPlayer,
    rpcLeaveJail,
    rpcBuildHouse,
    rpcSellHouse,
    rpcMortgageProperty,
    rpcUnmortgageProperty,
    rpcDeclareBankruptcy,
    rpcCreateRoom,
    rpcJoinRoom,
    rpcLeaveRoom,
    rpcSetRoomConfig,
    rpcAddLocalPlayer,
    rpcStartGame,
    rpcRestartGame
};