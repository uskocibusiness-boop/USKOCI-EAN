import { DATA_EXPORT_PART_BYTES } from '../contracts/dataExport';
import { dataExportFileName, type SaveDataExportFileOptions, type SaveDataExportFileResult } from './dataExportFile.types';

type DirectoryPicker = (options: { mode: 'readwrite' }) => Promise<FileSystemDirectoryHandle>;
let saving = false;
const named = (error: unknown, name: string) => error instanceof Error && error.name === name;
const partLength = (size: number, index: number) => Math.min(DATA_EXPORT_PART_BYTES, size - index * DATA_EXPORT_PART_BYTES);
const sha256 = async (bytes: Uint8Array<ArrayBuffer>) => Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)), byte => byte.toString(16).padStart(2, '0')).join('');

/** New file in an explicitly selected directory; browser swap writes commit only after all parts. */
async function streamToDirectory(options: SaveDataExportFileOptions, fileName: string, picker: DirectoryPicker): Promise<SaveDataExportFileResult> {
  const { artifact, isCurrent, signal } = options, current = () => !signal.aborted && isCurrent();
  let directory: FileSystemDirectoryHandle | null = null, file: FileSystemFileHandle | null = null;
  let writable: FileSystemWritableFileStream | null = null, owned = false, downloadFailed = false, publishing = false, unconfirmedEntry = false;
  let known: { size: number; lastModified: number } | null = null;
  const hashes: string[] = [];
  const cleanup = async () => {
    let clean = true;
    if (writable) { try { await writable.abort(); } catch { clean = false; } writable = null; }
    if (!owned || !directory || !file || !known) return clean && !unconfirmedEntry;
    try {
      const present = await directory.getFileHandle(fileName), metadata = await present.getFile();
      // Refuse cleanup when another entry or another writer's contents are observed.
      if (!await present.isSameEntry(file)) { owned = false; return clean; }
      if (publishing) {
        // close() releases the writer lock. A getFile() after it may already see
        // somebody else's edit, so its size/mtime alone never establish ownership.
        if (metadata.size !== artifact.byteLength || hashes.length !== Math.ceil(artifact.byteLength / DATA_EXPORT_PART_BYTES)) return false;
        for (let index = 0; index < hashes.length; index++) {
          const bytes = new Uint8Array(await metadata.slice(index * DATA_EXPORT_PART_BYTES, (index + 1) * DATA_EXPORT_PART_BYTES).arrayBuffer());
          try { if (bytes.length !== partLength(artifact.byteLength, index) || await sha256(bytes) !== hashes[index]) return false; }
          finally { bytes.fill(0); }
        }
        const latest = await present.getFile(), entry = await directory.getFileHandle(fileName);
        if (!await entry.isSameEntry(file) || latest.size !== metadata.size || latest.lastModified !== metadata.lastModified) return false;
      } else if (metadata.size !== known.size || metadata.lastModified !== known.lastModified) return false;
      await directory.removeEntry(fileName); owned = false; return clean;
    } catch (error) { if (named(error, 'NotFoundError')) { owned = false; return clean; } return false; }
  };
  const failed = async (error: unknown): Promise<SaveDataExportFileResult> => {
    if (!await cleanup()) return { status: 'FAILED', code: 'CLEANUP_FAILED' };
    if (!current()) return { status: 'STALE' };
    if (!directory && named(error, 'AbortError')) return { status: 'CANCELLED' };
    if (!directory && named(error, 'SecurityError')) return { status: 'UNSUPPORTED' };
    return { status: 'FAILED', code: downloadFailed ? 'DOWNLOAD_FAILED' : 'WRITE_FAILED' };
  };
  try {
    // Keep the user gesture for the picker. showSaveFilePicker may truncate a
    // selected existing file, so choose a directory and inspect the exact name.
    const selected = await picker.call(window, { mode: 'readwrite' }); directory = selected;
    if (!current()) return { status: 'STALE' };
    // create:true also returns an existing file. Serialize app tabs before the
    // first existence read and retain the origin lock through rollback cleanup.
    return await navigator.locks.request(`uskoci-export:${fileName}`, { mode: 'exclusive', ifAvailable: true }, async lock => {
      if (!lock) return { status: 'BUSY' };
      try {
        try { await selected.getFileHandle(fileName); return { status: 'FAILED', code: 'EXISTS' }; }
        catch (error) { if (!named(error, 'NotFoundError')) throw error; }
        if (!current()) return { status: 'STALE' };
        file = await selected.getFileHandle(fileName, { create: true });
        const initial = await file.getFile();
        if (initial.size !== 0) return { status: 'FAILED', code: 'EXISTS' };
        unconfirmedEntry = true; known = { size: 0, lastModified: initial.lastModified };
        if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
        const exclusive = { keepExistingData: true, mode: 'exclusive' as const };
        writable = await file.createWritable(exclusive);
        const locked = await file.getFile();
        if (locked.size !== 0 || locked.lastModified !== initial.lastModified) {
          unconfirmedEntry = false; owned = false; await writable.abort(); writable = null; return { status: 'FAILED', code: 'EXISTS' };
        }
        owned = true; unconfirmedEntry = false;
        for (let index = 0; index < Math.ceil(artifact.byteLength / DATA_EXPORT_PART_BYTES); index++) {
          if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
          let bytes: Uint8Array;
          try { bytes = await artifact.readPart(index, signal); }
          catch (error) { downloadFailed = true; throw error; }
          try {
            if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
            if (!(bytes instanceof Uint8Array) || bytes.length !== partLength(artifact.byteLength, index)) throw new Error('EXPORT_PART_INVALID');
            hashes.push(await sha256(bytes as Uint8Array<ArrayBuffer>));
            if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
            await writable.write(bytes as Uint8Array<ArrayBuffer>);
          } finally { bytes?.fill(0); }
        }
        if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
        const beforeCommit = await file.getFile();
        if (beforeCommit.size !== 0 || beforeCommit.lastModified !== initial.lastModified) {
          unconfirmedEntry = false; owned = false; await writable.abort(); writable = null; return { status: 'FAILED', code: 'EXISTS' };
        }
        if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
        publishing = true;
        await writable.close(); writable = null;
        const saved = await file.getFile();
        if (saved.size !== artifact.byteLength) throw new Error('EXPORT_FILE_INVALID');
        // Verify the physical file through bounded slices; retain only hashes in JS.
        for (let index = 0; index < hashes.length; index++) {
          if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
          const bytes = new Uint8Array(await saved.slice(index * DATA_EXPORT_PART_BYTES, (index + 1) * DATA_EXPORT_PART_BYTES).arrayBuffer());
          try { if (bytes.length !== partLength(artifact.byteLength, index) || await sha256(bytes) !== hashes[index]) throw new Error('EXPORT_FILE_INVALID'); }
          finally { bytes.fill(0); }
        }
        if (!current()) return await cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
        owned = false; return { status: 'SAVED', fileName };
      } catch (error) { return failed(error); }
    });
  } catch (error) { return failed(error); }

}

/** Compatible browser download: the browser materializes a complete Blob.
 * Application buffers stay per-part, but this fallback is NOT bounded disk streaming. */
async function browserDownload({ artifact, isCurrent, signal }: SaveDataExportFileOptions, fileName: string): Promise<SaveDataExportFileResult> {
  const current = () => !signal.aborted && isCurrent();
  if (typeof document === 'undefined' || !document.body || typeof URL.createObjectURL !== 'function'
    || typeof URL.revokeObjectURL !== 'function' || typeof ReadableStream !== 'function' || typeof Response !== 'function') return { status: 'UNSUPPORTED' };
  let url: string | null = null, link: HTMLAnchorElement | null = null, downloadFailed = false;
  let index = 0, ended = false, streamController: ReadableStreamDefaultController<Uint8Array> | null = null;
  const revoke = () => { if (url) { URL.revokeObjectURL(url); url = null; } signal.removeEventListener('abort', revoke); };
  const abortRead = () => { if (!ended) { ended = true; streamController?.error(new Error('EXPORT_DOWNLOAD_RETIRED')); } };
  try {
    const stream = new ReadableStream<Uint8Array>({
      start(controller) { streamController = controller; },
      async pull(controller) {
        let bytes: Uint8Array | null = null;
        try {
          if (!current()) throw new Error('EXPORT_DOWNLOAD_RETIRED');
          try { bytes = await artifact.readPart(index, signal); } catch (error) { downloadFailed = true; throw error; }
          if (!current()) throw new Error('EXPORT_DOWNLOAD_RETIRED');
          if (!(bytes instanceof Uint8Array) || bytes.length !== partLength(artifact.byteLength, index)) throw new Error('EXPORT_PART_INVALID');
          // Hand a copy to the browser's Blob consumer, then wipe the app's part.
          // There is no application array retaining all of the copy's parts.
          controller.enqueue(new Uint8Array(bytes)); index++;
          if (index === Math.ceil(artifact.byteLength / DATA_EXPORT_PART_BYTES)) { ended = true; controller.close(); }
        } catch (error) { if (!ended) { ended = true; controller.error(error); } }
        finally { bytes?.fill(0); }
      },
    });
    signal.addEventListener('abort', abortRead, { once: true });
    const blob = await new Response(stream, { headers: { 'Content-Type': 'application/json' } }).blob();
    signal.removeEventListener('abort', abortRead);
    if (!current()) return { status: 'STALE' };
    if (blob.size !== artifact.byteLength) return { status: 'FAILED', code: 'INVALID' };
    url = URL.createObjectURL(blob); signal.addEventListener('abort', revoke, { once: true });
    link = document.createElement('a'); link.href = url; link.download = fileName; link.rel = 'noopener';
    link.style.display = 'none'; document.body.appendChild(link);
    if (!current()) { revoke(); return { status: 'STALE' }; }
    link.click(); setTimeout(revoke, 1000);
    return { status: 'DOWNLOAD_STARTED', fileName };
  } catch {
    revoke(); return current() ? { status: 'FAILED', code: downloadFailed ? 'DOWNLOAD_FAILED' : 'WRITE_FAILED' } : { status: 'STALE' };
  } finally { signal.removeEventListener('abort', abortRead); link?.remove(); }
}

export async function saveDataExportFile(options: SaveDataExportFileOptions): Promise<SaveDataExportFileResult> {
  if (options.signal.aborted || !options.isCurrent()) return { status: 'STALE' };
  const fileName = dataExportFileName(options.artifact);
  if (!fileName) return { status: 'FAILED', code: 'INVALID' };
  if (saving) return { status: 'BUSY' };
  saving = true;
  try {
    const picker = typeof window === 'undefined' ? undefined : (window as unknown as { showDirectoryPicker?: DirectoryPicker }).showDirectoryPicker;
    if (picker && typeof crypto !== 'undefined' && crypto.subtle
      && typeof navigator !== 'undefined' && typeof navigator.locks?.request === 'function') {
      const result = await streamToDirectory(options, fileName, picker);
      if (result.status !== 'UNSUPPORTED') return result;
    }
    return await browserDownload(options, fileName);
  } finally { saving = false; }
}
