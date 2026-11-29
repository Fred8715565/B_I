import { describe, it, expect, vi, beforeEach } from 'vitest';
import { R$, esc, pos, lim, dflt, icost, rent, nxt, BOARD_DATA, PC, GC, IC, CARDS, GAME_CONSTANTS } from '../js/config.js';

describe('config.js - Utility Functions', () => {
  describe('R$ - Currency Formatter', () => {
    it('formats positive numbers correctly', () => {
      expect(R$(15000)).toBe('R$ 15.000');
      expect(R$(1000)).toBe('R$ 1.000');
      expect(R$(0)).toBe('R$ 0');
    });

    it('handles null/undefined as zero', () => {
      expect(R$(null)).toBe('R$ 0');
      expect(R$(undefined)).toBe('R$ 0');
    });

    it('formats decimal numbers using pt-BR locale', () => {
      expect(R$(1500.5)).toBe('R$ 1.500,5');
    });
  });

  describe('esc - HTML Escape', () => {
    it('escapes HTML special characters to entities', () => {
      expect(esc('a & b')).toBe('a &amp; b');
      expect(esc('<script>')).toBe('&lt;script&gt;');
      expect(esc('"quoted"')).toBe('&quot;quoted&quot;');
      const input = 'it' + String.fromCharCode(39) + 's';
      const expected = 'it&#39;s';
      expect(esc(input)).toBe(expected);
    });

    it('handles empty string and null', () => {
      expect(esc('')).toBe('');
      expect(esc(null)).toBe('');
      expect(esc(undefined)).toBe('');
    });

    it('returns string for non-string input', () => {
      expect(esc(123)).toBe('123');
      expect(esc(true)).toBe('true');
    });
  });

  describe('pos - Board Position Calculator', () => {
    it('calculates bottom row (0-10)', () => {
      expect(pos(0)).toEqual([11, 11]);
      expect(pos(5)).toEqual([11, 6]);
      expect(pos(10)).toEqual([11, 1]);
    });

    it('calculates left column (11-20)', () => {
      expect(pos(11)).toEqual([10, 1]);
      expect(pos(15)).toEqual([6, 1]);
      expect(pos(20)).toEqual([1, 1]);
    });

    it('calculates top row (21-30)', () => {
      expect(pos(21)).toEqual([1, 2]);
      expect(pos(25)).toEqual([1, 6]);
      expect(pos(30)).toEqual([1, 11]);
    });

    it('calculates right column (31-39)', () => {
      expect(pos(31)).toEqual([2, 11]);
      expect(pos(35)).toEqual([6, 11]);
      expect(pos(39)).toEqual([10, 11]);
    });
  });

  describe('lim - Rent Limit Calculator', () => {
    it('calculates limit based on property price (60% of price, rounded to 50)', () => {
      expect(lim(1)).toBe(400);
      expect(lim(39)).toBe(2400);
    });

    it('returns 0 for non-property squares (price = 0)', () => {
      expect(lim(0)).toBe(0);
      expect(lim(2)).toBe(0);
      expect(lim(10)).toBe(0);
      expect(lim(20)).toBe(0);
      expect(lim(30)).toBe(0);
    });
  });

  describe('dflt - Default Rent Calculator', () => {
    it('calculates 50% of limit, rounded to 50', () => {
      expect(dflt(1)).toBe(200);
      expect(dflt(39)).toBe(1200);
    });

    it('returns 0 for non-property squares (price = 0)', () => {
      expect(dflt(0)).toBe(0);
      expect(dflt(2)).toBe(0);
      expect(dflt(10)).toBe(0);
    });
  });

  describe('icost - Investment Cost Calculator', () => {
    it('calculates ceil(price / 20) * 10', () => {
      expect(icost(1)).toBe(300);
      expect(icost(39)).toBe(2000);
    });

    it('returns 0 for non-property squares (price = 0)', () => {
      expect(icost(0)).toBe(0);
      expect(icost(2)).toBe(0);
    });
  });

  describe('rent - Rent Calculator', () => {
    const mockRoomData = {
      rt: { '1': 300 },
      iv: { '1': true }
    };

    it('uses saved rent value when available', () => {
      expect(rent(1, mockRoomData)).toBe(600);
    });

    it('uses default rent when not saved', () => {
      expect(rent(1, {})).toBe(200);
    });

    it('does not double when not invested', () => {
      expect(rent(1, { rt: { '1': 300 }, iv: {} })).toBe(300);
    });

    it('returns 0 for invalid index', () => {
      expect(rent(99, {})).toBe(0);
    });
  });

  describe('nxt - Next Active Player', () => {
    it('returns next active player index', () => {
      const roomData = {
        ord: ['p1', 'p2', 'p3'],
        t: 0
      };
      const active = (id) => true;
      expect(nxt(roomData, active)).toBe(1);
    });

    it('skips inactive players', () => {
      const roomData = {
        ord: ['p1', 'p2', 'p3'],
        t: 0
      };
      const active = (id) => id !== 'p2';
      expect(nxt(roomData, active)).toBe(2);
    });

    it('wraps around to first player', () => {
      const roomData = {
        ord: ['p1', 'p2'],
        t: 1
      };
      const active = (id) => true;
      expect(nxt(roomData, active)).toBe(0);
    });

    it('handles empty ord array', () => {
      const roomData = { ord: [], t: 0 };
      expect(nxt(roomData, () => true)).toBe(0);
    });
  });
});

describe('config.js - Constants', () => {
  describe('BOARD_DATA', () => {
    it('has 40 squares', () => {
      expect(BOARD_DATA).toHaveLength(40);
    });

    it('each square has required properties', () => {
      BOARD_DATA.forEach(square => {
        expect(square).toHaveProperty('n');
        expect(square).toHaveProperty('t');
        expect(square).toHaveProperty('p');
        expect(square).toHaveProperty('g');
      });
    });

    it('has correct start square', () => {
      expect(BOARD_DATA[0].n).toBe('Início');
      expect(BOARD_DATA[0].t).toBe('S');
      expect(BOARD_DATA[0].p).toBe(0);
    });

    it('has correct jail square', () => {
      expect(BOARD_DATA[10].n).toBe('Prisão');
      expect(BOARD_DATA[10].t).toBe('J');
    });

    it('has correct go-to-jail square', () => {
      expect(BOARD_DATA[30].n).toBe('Vá para a Prisão');
      expect(BOARD_DATA[30].t).toBe('G');
    });
  });

  describe('PC - Player Colors', () => {
    it('has 6 colors', () => {
      expect(PC).toHaveLength(6);
    });

    it('all are valid hex colors', () => {
      PC.forEach(color => {
        expect(color).toMatch(/^#[0-9a-fA-F]{6}$/);
      });
    });
  });

  describe('GC - Group Colors', () => {
    it('has 8 groups (0-7)', () => {
      expect(Object.keys(GC)).toHaveLength(8);
      expect(GC[0]).toBe('#8b5a3c');
      expect(GC[7]).toBe('#2f5fd0');
    });
  });

  describe('IC - Square Icons', () => {
    it('has icons for all special square types', () => {
      expect(IC.S).toBe('🏁');
      expect(IC.C).toBe('❓');
      expect(IC.X).toBe('💸');
      expect(IC.T).toBe('🚉');
      expect(IC.U).toBe('💡');
      expect(IC.J).toBe('🔒');
      expect(IC.F).toBe('🅿️');
      expect(IC.G).toBe('🚔');
    });
  });

  describe('CARDS - Chance/Community Chest Cards', () => {
    it('has 8 cards', () => {
      expect(CARDS).toHaveLength(8);
    });

    it('each card has text and effect', () => {
      CARDS.forEach(card => {
        expect(card).toHaveLength(2);
        expect(typeof card[0]).toBe('string');
        expect(typeof card[1]).toBeDefined();
      });
    });

    it('has go and jail cards', () => {
      const goCard = CARDS.find(c => c[1] === 'go');
      const jailCard = CARDS.find(c => c[1] === 'jail');
      expect(goCard).toBeDefined();
      expect(jailCard).toBeDefined();
    });
  });

  describe('GAME_CONSTANTS', () => {
    it('has all required constants', () => {
      expect(GAME_CONSTANTS.BOARD_SQUARES).toBe(40);
      expect(GAME_CONSTANTS.MAX_PLAYERS).toBe(6);
      expect(GAME_CONSTANTS.MIN_PLAYERS).toBe(2);
      expect(GAME_CONSTANTS.JAIL_POSITION).toBe(10);
      expect(GAME_CONSTANTS.GO_POSITION).toBe(0);
      expect(GAME_CONSTANTS.MAX_DOUBLES).toBe(3);
      expect(GAME_CONSTANTS.JAIL_MAX_TURNS).toBe(3);
      expect(GAME_CONSTANTS.JAIL_FINE).toBe(500);
      expect(GAME_CONSTANTS.INVEST_MULTIPLIER).toBe(2);
      expect(GAME_CONSTANTS.MORTGAGE_VALUE_PCT).toBe(0.5);
      expect(GAME_CONSTANTS.UNMORTGAGE_PCT).toBe(1.1);
      expect(GAME_CONSTANTS.RENT_LIMIT_PCT).toBe(0.6);
      expect(GAME_CONSTANTS.DEFAULT_RENT_PCT).toBe(0.5);
      expect(GAME_CONSTANTS.RENT_STEP).toBe(50);
      expect(GAME_CONSTANTS.INVEST_COST_DIVISOR).toBe(20);
      expect(GAME_CONSTANTS.INVEST_COST_MULTIPLIER).toBe(10);
    });
  });
});