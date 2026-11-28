/**
 * Configuração do Supabase e constantes do Banco Imobiliário.
 *
 * Este arquivo é importado por bi.html e supabase-adapter.js.
 * A chave incluída é uma chave publishable (pública), nunca use aqui
 * uma chave sb_secret ou service_role.
 */

export const SUPABASE_CONFIG = {
    url: 'https://ihzkfwvwbefquvkojugn.supabase.co',
    anonKey: 'sb_publishable_x4TwzwvNFCapB8vZWWF9cg_otefmU7R'
};

// Formata valores em reais.
export function R$(valor) {
    return 'R$ ' + Number(valor || 0).toLocaleString('pt-BR');
}

// Evita que textos de jogadores sejam interpretados como HTML.
export function esc(valor) {
    return String(valor ?? '').replace(/[&<>"']/g, caractere => ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;'
    })[caractere]);
}

// Link completo usado para convidar outra pessoa para a sala atual.
export const BASE = new URL('../index.html', import.meta.url).href;

// Cores dos seis jogadores.
export const PC = [
    '#e53935', '#1e6bff', '#f5f5f5', '#ffc83d', '#262626', '#1faa59'
];

// Letras e números usados para gerar códigos de sala fáceis de ler.
export const AL = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

// Dados das casas do tabuleiro. Os preços são multiplicados por 10.
export const BOARD_DATA = `Início,S,0,;Leblon,P,60,0;Sorte ou Revés,C,0,;Ipanema,P,60,0;Imposto de Renda,X,200,;Terminal Aéreo,T,200,;Copacabana,P,100,1;Sorte ou Revés,C,0,;Botafogo,P,100,1;Flamengo,P,120,1;Prisão,J,0,;Pinheiros,P,140,2;Cia. de Energia,U,150,;Vila Madalena,P,140,2;Moema,P,160,2;Terminal Rodoviário,T,200,;Santa Teresa,P,180,3;Sorte ou Revés,C,0,;Lapa,P,180,3;Tijuca,P,200,3;Parada Livre,F,0,;Savassi,P,220,4;Sorte ou Revés,C,0,;Lourdes,P,220,4;Funcionários,P,240,4;Terminal Marítimo,T,200,;Boa Viagem,P,260,5;Pituba,P,260,5;Cia. de Água,U,150,;Meireles,P,280,5;Vá para a Prisão,G,0,;Jardins,P,300,6;Itaim Bibi,P,300,6;Sorte ou Revés,C,0,;Av. Paulista,P,320,6;Terminal Ferroviário,T,200,;Sorte ou Revés,C,0,;Asa Sul,P,350,7;Taxa de Luxo,X,100,;Lago Sul,P,400,7`.split(';').map(item => {
    const partes = item.split(',');
    return {
        n: partes[0],
        t: partes[1],
        p: Number(partes[2]) * 10,
        g: partes[3]
    };
});

// Posição de cada casa na grade 11 x 11 do tabuleiro.
export function pos(indice) {
    if (indice <= 10) return [11, 11 - indice];
    if (indice <= 20) return [11 - (indice - 10), 1];
    if (indice <= 30) return [1, 1 + (indice - 20)];
    return [1 + (indice - 30), 11];
}

export const SQUARE_POSITIONS = BOARD_DATA.map((_, indice) => pos(indice));

// Cores dos grupos de propriedades (o grupo vem como texto no tabuleiro).
export const GC = {
    0: '#8b5a3c',
    1: '#7ec8e3',
    2: '#d6409f',
    3: '#f28c28',
    4: '#d62839',
    5: '#f4d03f',
    6: '#2e9d57',
    7: '#2f5fd0'
};

// Ícones das casas especiais.
export const IC = {
    S: '🏁',
    C: '❓',
    X: '💸',
    T: '🚉',
    U: '💡',
    J: '🔒',
    F: '🅿️',
    G: '🚔'
};

// Peão, casa e edifício usados na representação visual do tabuleiro.
export const PAWN = '<svg viewBox="0 0 24 36" aria-hidden="true"><circle cx="12" cy="7" r="5"/><path d="M8 13h8l3 15H5z"/><path d="M3 31h18v3H3z"/></svg>';
export const HS = '<svg viewBox="0 0 32 32" aria-hidden="true"><path d="M3 15 16 4l13 11v14H3z"/><path class="w" d="M13 20h6v9h-6z"/></svg>';
export const TW = '<svg viewBox="0 0 32 32" aria-hidden="true"><path d="M5 3h22v27H5z"/><path class="w" d="M9 7h5v5H9zm9 0h5v5h-5zm-9 9h5v5H9zm9 0h5v5h-5zM13 24h6v6h-6z"/></svg>';

// Cartas de Sorte ou Revés.
export const CARDS = [
    ['Você ganhou na loteria: receba R$ 1.500.', 1500],
    ['Conserto do carro: pague R$ 800.', -800],
    ['Aniversário: receba R$ 500.', 500],
    ['Multa de trânsito: pague R$ 600.', -600],
    ['Restituição do imposto: receba R$ 1.000.', 1000],
    ['IPTU atrasado: pague R$ 1.200.', -1200],
    ['Avance até o Início e receba o salário.', 'go'],
    ['Vá direto para a Prisão.', 'jail']
];

// Limite máximo, aluguel inicial e custo de investimento.
export function lim(indice) {
    const casa = BOARD_DATA[indice];
    if (!casa) return 0;
    return Math.ceil(casa.p * 0.6 / 50) * 50;
}

export function dflt(indice) {
    return Math.round(lim(indice) * 0.5 / 50) * 50;
}

export function icost(indice) {
    const casa = BOARD_DATA[indice];
    if (!casa) return 0;
    return Math.ceil(casa.p / 20) * 10;
}

// Calcula o aluguel com base no estado da sala (rt = aluguel; iv = investimento).
export function rent(indice, dadosSala = {}) {
    const valorSalvo = dadosSala?.rt?.[indice];
    const valorBase = Number(valorSalvo) > 0 ? Number(valorSalvo) : dflt(indice);
    return valorBase * (dadosSala?.iv?.[indice] ? 2 : 1);
}

// Retorna o próximo índice de jogador que ainda está ativo.
export function nxt(dadosSala, jogadorAtivo) {
    if (!dadosSala?.ord?.length) return 0;
    let indice = Number(dadosSala.t) || 0;
    let tentativas = 0;
    do {
        indice = (indice + 1) % dadosSala.ord.length;
        tentativas++;
    } while (tentativas <= dadosSala.ord.length && !jogadorAtivo(dadosSala.ord[indice]));
    return indice;
}

// Compatibilidade com os nomes antigos usados em algumas versões do projeto.
export const PAWN_COLORS = PC;
export const SQUARE_GROUPS = GC;
export const SQUARE_ICONS = IC;
export const GAME_CONSTANTS = {
    BOARD_SQUARES: 40,
    MAX_PLAYERS: 6,
    MIN_PLAYERS: 2,
    JAIL_POSITION: 10,
    GO_POSITION: 0,
    MAX_DOUBLES: 3,
    JAIL_MAX_TURNS: 3,
    JAIL_FINE: 500,
    INVEST_MULTIPLIER: 2,
    MORTGAGE_VALUE_PCT: 0.5,
    UNMORTGAGE_PCT: 1.1,
    RENT_LIMIT_PCT: 0.6,
    DEFAULT_RENT_PCT: 0.5,
    RENT_STEP: 50,
    INVEST_COST_DIVISOR: 20,
    INVEST_COST_MULTIPLIER: 10
};
