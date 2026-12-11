/**
 * FA-057: concurrent reads of the same photo in the same exact context share one network read.
 * Subscriber-owned single flight: every caller keeps its own signal; the shared read is aborted
 * only when the last caller leaves. Nothing is retained after the read settles: a later read,
 * a retry after failure or a read for another account/revision/context starts a new request.
 */
export function createReadFlights<T>() {
  type Flight = { promise: Promise<T>; abort: AbortController; subscribers: number };
  const flights = new Map<string, Flight>();
  const retire = (key: string, flight: Flight) => { if (flights.get(key) === flight) flights.delete(key); };
  return {
    join(key: string, start: (signal: AbortSignal) => Promise<T>, signal?: AbortSignal, aborted?: () => T): Promise<T> {
      if (signal?.aborted && aborted) return Promise.resolve(aborted());
      let flight = flights.get(key);
      if (!flight) {
        const abort = new AbortController();
        let started: Promise<T>;
        // Dispatch synchronously, as an unshared read would.
        try { started = Promise.resolve(start(abort.signal)); } catch (error) { started = Promise.reject(error); }
        const created: Flight = { abort, subscribers: 0, promise: started };
        created.promise.then(() => retire(key, created), () => retire(key, created));
        flights.set(key, created); flight = created;
      }
      const mine = flight; mine.subscribers += 1;
      return new Promise<T>((resolve, reject) => {
        let left = false;
        const leave = () => {
          if (left) return false;
          left = true; signal?.removeEventListener('abort', onAbort); mine.subscribers -= 1;
          return true;
        };
        const onAbort = () => {
          if (!leave()) return;
          if (mine.subscribers === 0) { retire(key, mine); mine.abort.abort(); }
          if (aborted) resolve(aborted()); else reject(new Error('READ_ABORTED'));
        };
        signal?.addEventListener('abort', onAbort, { once: true });
        // `start` dispatches before this subscriber is installed. If it synchronously
        // caused the caller to leave, the abort event has already passed.
        if (signal?.aborted) onAbort();
        mine.promise.then(value => { if (leave()) resolve(value); }, error => { if (leave()) reject(error); });
      });
    },
    get size() { return flights.size; },
  };
}
