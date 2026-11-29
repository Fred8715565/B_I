import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';

// Mock the Supabase client before importing the adapter
vi.mock('https://esm.sh/@supabase/supabase-js@2', () => ({
  createClient: vi.fn(() => ({
    from: vi.fn(() => ({
      select: vi.fn().mockReturnThis(),
      eq: vi.fn().mockReturnThis(),
      single: vi.fn().mockResolvedValue({ data: null, error: null }),
      upsert: vi.fn().mockResolvedValue({ data: null, error: null }),
      delete: vi.fn().mockReturnThis(),
      insert: vi.fn().mockResolvedValue({ data: null, error: null }),
      update: vi.fn().mockReturnThis(),
      order: vi.fn().mockReturnThis(),
    })),
    rpc: vi.fn().mockResolvedValue({ data: null, error: null }),
    channel: vi.fn().mockReturnValue({
      on: vi.fn().mockReturnThis(),
      subscribe: vi.fn().mockResolvedValue(true),
      on: vi.fn().mockReturnThis(),
    }),
    removeChannel: vi.fn(),
    auth: {
      getSession: vi.fn().mockResolvedValue({ data: { session: null } }),
      signInAnonymously: vi.fn().mockResolvedValue({ data: { user: null }, error: null }),
      signOut: vi.fn().mockResolvedValue({ error: null }),
      onAuthStateChange: vi.fn().mockReturnValue({ data: { subscription: { unsubscribe: vi.fn() } } }),
    },
  })),
}));

vi.mock('../js/config.js', () => ({
  SUPABASE_CONFIG: {
    url: 'https://test.supabase.co',
    anonKey: 'test-key'
  }
}));

const { deepClone, mergeRecursive, docToSnap } = await import('../js/supabase-adapter.js');

describe('supabase-adapter.js - Utility Functions', () => {
  describe('deepClone', () => {
    it('clones primitive values', () => {
      expect(deepClone(42)).toBe(42);
      expect(deepClone('hello')).toBe('hello');
      expect(deepClone(true)).toBe(true);
      expect(deepClone(null)).toBe(null);
    });

    it('clones objects deeply', () => {
      const original = { a: 1, b: { c: 2 } };
      const cloned = deepClone(original);
      expect(cloned).toEqual(original);
      expect(cloned).not.toBe(original);
      expect(cloned.b).not.toBe(original.b);
    });

    it('clones arrays deeply', () => {
      const original = [1, [2, 3], { a: 4 }];
      const cloned = deepClone(original);
      expect(cloned).toEqual(original);
      expect(cloned).not.toBe(original);
      expect(cloned[1]).not.toBe(original[1]);
      expect(cloned[2]).not.toBe(original[2]);
    });
  });

  describe('mergeRecursive', () => {
    it('merges objects recursively', () => {
      const target = { a: 1, b: { c: 2, d: 3 } };
      const patch = { b: { c: 20, e: 4 } };
      const result = mergeRecursive(target, patch);
      expect(result).toEqual({ a: 1, b: { c: 20, d: 3, e: 4 } });
    });

    it('replaces arrays entirely', () => {
      const target = { arr: [1, 2, 3] };
      const patch = { arr: [4, 5] };
      const result = mergeRecursive(target, patch);
      expect(result).toEqual({ arr: [4, 5] });
    });

    it('removes keys when patch value is null', () => {
      const target = { a: 1, b: 2, c: 3 };
      const patch = { b: null };
      const result = mergeRecursive(target, patch);
      expect(result).toEqual({ a: 1, c: 3 });
    });

    it('removes keys when patch value is empty object', () => {
      const target = { a: 1, b: { x: 1 } };
      const patch = { b: {} };
      const result = mergeRecursive(target, patch);
      expect(result).toEqual({ a: 1 });
    });

    it('handles undefined target', () => {
      const patch = { a: 1 };
      const result = mergeRecursive(undefined, patch);
      expect(result).toEqual({ a: 1 });
    });

    it('handles null target', () => {
      const patch = { a: 1 };
      const result = mergeRecursive(null, patch);
      expect(result).toEqual({ a: 1 });
    });

    it('does not mutate original objects', () => {
      const target = { a: 1, b: { c: 2 } };
      const patch = { b: { d: 3 } };
      const targetCopy = deepClone(target);
      mergeRecursive(target, patch);
      expect(target).toEqual(targetCopy);
    });

    it('handles primitive patch values', () => {
      expect(mergeRecursive({ a: 1 }, 'string')).toBe('string');
      expect(mergeRecursive({ a: 1 }, 42)).toBe(42);
      expect(mergeRecursive({ a: 1 }, true)).toBe(true);
      expect(mergeRecursive({ a: 1 }, null)).toBe(null);
    });

    it('handles nested merges', () => {
      const target = { user: { profile: { name: 'John', age: 30 }, settings: { theme: 'dark' } } };
      const patch = { user: { profile: { age: 31 }, settings: { notifications: true } } };
      const result = mergeRecursive(target, patch);
      expect(result).toEqual({
        user: {
          profile: { name: 'John', age: 31 },
          settings: { theme: 'dark', notifications: true }
        }
      });
    });
  });

  describe('docToSnap', () => {
    it('creates snapshot from row data', () => {
      const row = { data: { players: 2 }, version: 5 };
      const snap = docToSnap('ABC123', row);
      expect(snap.id).toBe('ABC123');
      expect(snap.exists).toBe(true);
      expect(snap.data()).toEqual({ players: 2 });
      expect(snap.version).toBe(5);
    });

    it('handles null row', () => {
      const snap = docToSnap('ABC123', null);
      expect(snap.id).toBe('ABC123');
      expect(snap.exists).toBe(false);
      expect(snap.data()).toBeNull();
      expect(snap.version).toBe(0);
    });

    it('handles undefined row', () => {
      const snap = docToSnap('ABC123', undefined);
      expect(snap.exists).toBe(false);
      expect(snap.data()).toBeNull();
    });

    it('handles row without version', () => {
      const row = { data: { test: true } };
      const snap = docToSnap('CODE', row);
      expect(snap.version).toBe(0);
    });
  });
});
