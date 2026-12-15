import { expect, it, vi } from 'vitest';
import { EventsOn } from '../../src/bridge/runtime';

const { subscribe } = vi.hoisted(() => ({ subscribe: vi.fn() }));
vi.mock('@wailsio/runtime', () => ({ Events: { On: subscribe } }));

it('unwraps Wails v3 event data and returns the listener disposer', () => {
  const dispose = vi.fn();
  subscribe.mockReturnValue(dispose);
  const receive = vi.fn();
  const stop = EventsOn('search-results', receive);
  const batch = { seq: 1, results: [] };
  expect(subscribe).toHaveBeenCalledWith('search-results', expect.any(Function));
  subscribe.mock.calls[0][1]({ data: batch });
  expect(receive).toHaveBeenCalledWith(batch);
  stop();
  expect(dispose).toHaveBeenCalledOnce();
});
