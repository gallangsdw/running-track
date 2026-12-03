import { describe, expect, it, vi } from 'vitest';
import { GearService, mapSessionTypeToGearTag } from './gear.service';

describe('GearService', () => {
  it('maps sessionType to gear tag correctly', () => {
    expect(mapSessionTypeToGearTag('easy')).toBe('easy');
    expect(mapSessionTypeToGearTag('long')).toBe('long');
    expect(mapSessionTypeToGearTag('threshold')).toBe('speed');
    expect(mapSessionTypeToGearTag('interval')).toBe('speed');
    expect(mapSessionTypeToGearTag('race')).toBe('speed');
    expect(mapSessionTypeToGearTag('rest')).toBeNull();
  });

  it('creates default gear by clearing previous default in transaction', async () => {
    const updateWhere = vi.fn().mockResolvedValue(undefined);
    const updateSet = vi.fn().mockReturnValue({ where: updateWhere });
    const insertReturning = vi.fn().mockResolvedValue([
      {
        id: 'gear-1',
        type: 'shoe',
        name: 'Novablast 4',
        isDefault: true,
      },
    ]);
    const insertValues = vi.fn().mockReturnValue({ returning: insertReturning });

    const tx = {
      update: vi.fn().mockReturnValue({ set: updateSet }),
      insert: vi.fn().mockReturnValue({ values: insertValues }),
    };

    const db = {
      transaction: vi.fn(async (cb: (t: typeof tx) => Promise<unknown>) => cb(tx)),
    };

    const service = new GearService({ db } as never);
    const created = await service.createGear('user-1', {
      type: 'shoe',
      name: 'Novablast 4',
      isDefault: true,
    });

    expect(created.id).toBe('gear-1');
    expect(tx.update).toHaveBeenCalledTimes(1);
    expect(tx.insert).toHaveBeenCalledTimes(1);
  });

  it('filters apparel suggestions by sessionTag', async () => {
    const orderBy = vi.fn().mockResolvedValue([
      { id: 'a1', name: 'Singlet Race', brand: 'Nike', sessionTags: ['speed'] },
      { id: 'a2', name: 'T-Shirt Daily', brand: 'Adidas', sessionTags: ['easy', 'long'] },
    ]);
    const where = vi.fn().mockReturnValue({ orderBy });
    const from = vi.fn().mockReturnValue({ where });
    const select = vi.fn().mockReturnValue({ from });

    const service = new GearService({ db: { select } } as never);
    const speedApparel = await service.getApparelSuggestionsForSessionType(
      'user-1',
      'threshold',
    );
    expect(speedApparel).toHaveLength(1);
    expect(speedApparel[0].id).toBe('a1');

    const restApparel = await service.getApparelSuggestionsForSessionType(
      'user-1',
      'rest',
    );
    expect(restApparel).toEqual([]);
  });
});
