import { validateDocument, documentIdentity, type IBookDocument } from "../core/document";
const CATALOG_URL = "https://raw.githubusercontent.com/mh313-2/iBook-s-Library/main/manifest-v2.json";
interface ManifestEntry { id: string; title: string; path: string; gitBlobSHA: string; documentVersion: 1 | 2 }
interface Manifest { format: string; version: number; books: ManifestEntry[] }
async function gitBlobSha1(bytes: Uint8Array): Promise<string> {
  const header = new TextEncoder().encode("blob " + bytes.length + "\0");
  const body = new Uint8Array(header.length + bytes.length); body.set(header); body.set(bytes, header.length);
  const digest = await crypto.subtle.digest("SHA-1", body);
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, "0")).join("");
}
export async function fetchPublicCatalog(signal?: AbortSignal): Promise<Array<{ document: IBookDocument; id: string; title: string }>> {
  const response = await fetch(CATALOG_URL, { signal, cache: "no-cache" });
  if (!response.ok) throw new Error("The public library is currently unavailable.");
  const manifest = await response.json() as Manifest;
  if (manifest.format !== "com.foliostudio.ibook.catalog" || manifest.version !== 2 || !Array.isArray(manifest.books)) {
    throw new Error("The public library manifest has an unsupported format.");
  }
  const results = await Promise.all(manifest.books.map(async entry => {
    if (!/^[A-Za-z0-9_-]{1,80}$/.test(entry.id) || entry.path !== "books/" + entry.id + ".ibook") throw new Error("Invalid catalog entry.");
    const bookResponse = await fetch("https://raw.githubusercontent.com/mh313-2/iBook-s-Library/main/" + entry.path, { signal });
    if (!bookResponse.ok) throw new Error("Could not retrieve " + entry.id);
    const bytes = new Uint8Array(await bookResponse.arrayBuffer());
    if (await gitBlobSha1(bytes) !== entry.gitBlobSHA) throw new Error("Integrity check failed for " + entry.id);
    const document = JSON.parse(new TextDecoder().decode(bytes)) as unknown;
    if (!validateDocument(document)) throw new Error("Invalid document: " + entry.id);
    const identity = documentIdentity(document);
    if (identity.id !== entry.id || identity.title !== entry.title || document.version !== entry.documentVersion) throw new Error("Catalog metadata mismatch: " + entry.id);
    return { document, id: identity.id, title: identity.title };
  }));
  return results;
}