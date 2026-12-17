import { documentIdentity, validateDocument, type IBookDocument } from "../core/document";
export async function importIBook(file: File): Promise<IBookDocument> {
  if (file.size > 10 * 1024 * 1024) throw new Error("This .ibook file exceeds the 10 MiB safety limit.");
  let parsed: unknown;
  try { parsed = JSON.parse(await file.text()); } catch { throw new Error("The selected file is not valid JSON."); }
  if (!validateDocument(parsed)) throw new Error("The selected file is not a valid supported iBook document.");
  return parsed;
}
export function exportIBook(doc: IBookDocument): void {
  const { id } = documentIdentity(doc);
  const blob = new Blob([JSON.stringify(doc, null, 2) + "\n"], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement("a");
  anchor.href = url; anchor.download = id + ".ibook"; anchor.click();
  URL.revokeObjectURL(url);
}