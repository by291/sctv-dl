import { describe, expect, it } from 'vitest';

import { createEvictingToaster } from '@/ui/Toaster';

function getActiveTitles(toaster: ReturnType<typeof createEvictingToaster>): unknown[] {
  return toaster
    .getVisibleToasts()
    .filter((toast) => (toast as { message?: unknown }).message !== 'DISMISS')
    .map((toast) => toast.title);
}

describe('createEvictingToaster', () => {
  it('immediately displays new toasts and dismisses the oldest once max visible is reached', () => {
    const toaster = createEvictingToaster(4);

    toaster.create({ title: 'T1' });
    toaster.create({ title: 'T2' });
    toaster.create({ title: 'T3' });
    toaster.create({ title: 'T4' });

    expect(getActiveTitles(toaster)).toEqual(['T4', 'T3', 'T2', 'T1']);

    toaster.create({ title: 'T5' });

    expect(getActiveTitles(toaster)).toEqual(['T5', 'T4', 'T3', 'T2']);

    toaster.success({ title: 'T6' });

    expect(getActiveTitles(toaster)).toEqual(['T6', 'T5', 'T4', 'T3']);
  });

  it('updates an existing active toast in place without evicting other toasts', () => {
    const toaster = createEvictingToaster(4);

    const firstId = toaster.create({ id: 'pin-status', title: '已置顶' });
    toaster.create({ title: 'T2' });
    toaster.create({ title: 'T3' });
    toaster.create({ title: 'T4' });

    toaster.create({ id: firstId, title: '已取消置顶' });

    expect(getActiveTitles(toaster)).toEqual(['T4', 'T3', 'T2', '已取消置顶']);
  });

  it('never stalls incoming toasts in a queue under rapid bursts', () => {
    const toaster = createEvictingToaster(4);

    for (let index = 1; index <= 25; index += 1) {
      toaster.create({ title: `Burst ${index}` });
    }

    expect(getActiveTitles(toaster)).toEqual(['Burst 25', 'Burst 24', 'Burst 23', 'Burst 22']);
  });
});
