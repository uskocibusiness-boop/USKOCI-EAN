import { Directory, File, FileMode, type FileHandle } from 'expo-file-system';
import { DATA_EXPORT_PART_BYTES } from '../contracts/dataExport';
import { dataExportFileName, type SaveDataExportFileOptions, type SaveDataExportFileResult } from './dataExportFile.types';

let pickerActive = false;

/** Explicit directory selection; no sharing, persistent URI or background write. */
export async function saveDataExportFile({ artifact, isCurrent, signal }: SaveDataExportFileOptions): Promise<SaveDataExportFileResult> {
  const current = () => !signal.aborted && isCurrent();
  if (!current()) return { status: 'STALE' };
  const fileName = dataExportFileName(artifact);
  if (!fileName) return { status: 'FAILED', code: 'INVALID' };
  if (pickerActive) return { status: 'BUSY' };
  pickerActive = true;
  let ownedFile: File | null = null;
  let handle: FileHandle | null = null;
  const closeHandle = () => {
    const closing = handle; handle = null;
    try { closing?.close(); return true; } catch { return false; }
  };
  const cleanup = () => {
    const closed = closeHandle();
    if (!ownedFile) return closed;
    try { ownedFile.delete(); ownedFile = null; return closed; } catch { return false; }
  };
  try {
    const directory = await Directory.pickDirectoryAsync();
    // Native pickers can remain open after account or route changes.
    if (!current()) return { status: 'STALE' };
    const previous = directory.list();
    if (previous.some(item => item.name === fileName)) return { status: 'FAILED', code: 'EXISTS' };
    if (!current()) return { status: 'STALE' };
    let file: File;
    if (directory.uri.startsWith('file://')) {
      // File.create fails exclusively for an existing file. Android's local
      // Directory.createFile does not check createNewFile's return value.
      file = new File(directory, fileName);
      file.create({ overwrite: false, intermediates: false });
      ownedFile = file;
    } else if (directory.uri.startsWith('content://')) {
      // SAF requires Directory.createFile; File.create rejects content URIs.
      file = directory.createFile(fileName, 'application/json');
      const returned = new URL(file.uri), selected = new URL(directory.uri);
      if (returned.protocol !== 'content:' || returned.host !== selected.host || file.uri === directory.uri
        || previous.some(item => item.uri === file.uri) || !file.exists || file.size !== 0) {
        return { status: 'FAILED', code: 'EXISTS' };
      }
      ownedFile = file;
    } else return { status: 'UNSUPPORTED' };
    if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
    // SDK 58's write-only handle supports SAF content URIs. Await each write
    // before reusing/wiping its bytes or closing/deleting an interrupted file.
    handle = file.open(FileMode.WriteOnly);
    const partCount = Math.ceil(artifact.byteLength / DATA_EXPORT_PART_BYTES);
    for (let index = 0; index < partCount; index++) {
      if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
      let bytes: Uint8Array;
      try { bytes = await artifact.readPart(index, signal); }
      catch {
        if (!cleanup()) return { status: 'FAILED', code: 'CLEANUP_FAILED' };
        return current() ? { status: 'FAILED', code: 'DOWNLOAD_FAILED' } : { status: 'STALE' };
      }
      try {
        if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
        if (!(bytes instanceof Uint8Array) || bytes.byteLength !== Math.min(DATA_EXPORT_PART_BYTES, artifact.byteLength - index * DATA_EXPORT_PART_BYTES)) {
          return { status: 'FAILED', code: cleanup() ? 'INVALID' : 'CLEANUP_FAILED' };
        }
        await handle.writeBytes(bytes);
      } finally { bytes?.fill(0); }
    }
    if (!closeHandle()) return { status: 'FAILED', code: cleanup() ? 'WRITE_FAILED' : 'CLEANUP_FAILED' };
    if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
    if (!file.exists || file.size !== artifact.byteLength) {
      return { status: 'FAILED', code: cleanup() ? 'WRITE_FAILED' : 'CLEANUP_FAILED' };
    }
    // SDK 58 performs this digest on its IO dispatcher with a 64 KiB buffer;
    // the deprecated synchronous md5 property would block large/cloud SAF copies.
    const physicalMd5 = await file.digest('MD5');
    if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
    if (physicalMd5.toLowerCase() !== artifact.md5) {
      return { status: 'FAILED', code: cleanup() ? 'WRITE_FAILED' : 'CLEANUP_FAILED' };
    }
    if (!current()) return cleanup() ? { status: 'STALE' } : { status: 'FAILED', code: 'CLEANUP_FAILED' };
    ownedFile = null;
    return { status: 'SAVED', fileName };
  } catch (error) {
    if (!cleanup()) return { status: 'FAILED', code: 'CLEANUP_FAILED' };
    if (!current()) return { status: 'STALE' };
    const code = error && typeof error === 'object' && 'code' in error ? error.code : null;
    return code === 'ERR_PICKER_CANCELLED' || code === 'ERR_FILE_PICKING_CANCELLED'
      ? { status: 'CANCELLED' } : { status: 'FAILED', code: 'WRITE_FAILED' };
  } finally { closeHandle(); pickerActive = false; }
}
