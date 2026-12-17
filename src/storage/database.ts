import type { IBookDocument } from "../core/document";

const DB_NAME = "ibook-web";
const DB_VERSION = 1;
const STORE = "documents";
export interface StoredDocument { id: string; document: IBookDocument; updatedAt: number }

function openDatabase(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains(STORE)) db.createObjectStore(STORE, { keyPath: "id" });
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error ?? new Error("Could not open local database"));
  });
}
export async function saveDocument(record: StoredDocument): Promise<void> {
  const db = await openDatabase();
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(STORE, "readwrite");
    tx.objectStore(STORE).put(record);
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error ?? new Error("Could not save document"));
    tx.onabort = () => reject(tx.error ?? new Error("Document save aborted"));
  });
  db.close();
}
export async function getDocuments(): Promise<StoredDocument[]> {
  const db = await openDatabase();
  const records = await new Promise<StoredDocument[]>((resolve, reject) => {
    const request = db.transaction(STORE, "readonly").objectStore(STORE).getAll();
    request.onsuccess = () => resolve(request.result as StoredDocument[]);
    request.onerror = () => reject(request.error ?? new Error("Could not read documents"));
  });
  db.close();
  return records.sort((a, b) => a.document.version === 1
    ? (b.document.version === 1 ? a.document.book.title.localeCompare(b.document.book.title) : 1)
    : (b.document.version === 2 ? a.document.root.title.localeCompare(b.document.root.title) : -1));
}