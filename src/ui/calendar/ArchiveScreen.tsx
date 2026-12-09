

/** One of the three reads the archive is made of: what the planner already reads, nothing new. */
export type ArchiveSource<Row> = { state: 'loading' } | { state: 'error' } | { state: 'ready'; rows: readonly Row[] };
