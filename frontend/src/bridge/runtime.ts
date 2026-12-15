import { Events } from '@wailsio/runtime';

// Keep payload validation in the composables that own each event schema.
export function EventsOn(name: string, receive: (payload: unknown) => void): () => void {
  return Events.On(name, event => receive(event.data));
}
