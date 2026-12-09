/**
 * Small helpers for /documents/read, /documents/liveness and /verify results.
 * Used by the Node examples and, unchanged, by the browser demo (served at /lib/parse.js).
 * No dependencies.
 */

/** "dateOfExpiry" -> "Date of expiry", "portrait_replacement" -> "Portrait replacement". */
export function humanize(key) {
  const s = String(key)
    .replace(/[_.]+/g, " ")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .trim()
    .toLowerCase();
  return s.charAt(0).toUpperCase() + s.slice(1);
}

/**
 * Group the engine's `fields` by where they were read. Names without a prefix come
 * from the printed (visual) zone; "MRZ." and "Barcode." prefixes name those zones.
 * -> { printed: {...}, MRZ: {...}, Barcode: {...} }  (prefix removed from the names)
 */
export function splitFields(fields = {}) {
  const groups = { printed: {} };
  for (const [name, value] of Object.entries(fields ?? {})) {
    const dot = name.indexOf(".");
    const [group, key] = dot > 0 ? [name.slice(0, dot), name.slice(dot + 1)] : ["printed", name];
    (groups[group] ??= {})[key] = value;
  }
  return groups;
}

/** True when an ISO date (YYYY-MM-DD) is in the past. Masked or other formats -> false. */
export function isPast(value) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(value ?? ""));
  return m ? new Date(`${m[0]}T23:59:59Z`) < new Date() : false;
}

/**
 * The main values of a /documents/read result. The top-level fields can be null,
 * so each value falls back to the engine's own field names in `fields`.
 * Identifying values may be masked (pii_redacted: true), e.g. "D*******9".
 */
export function summarize(doc) {
  const f = doc?.fields ?? {};
  const first = (...values) => values.find((v) => v !== undefined && v !== null && v !== "") ?? null;
  const given = first(doc?.given_names, f.givenNames, f["MRZ.givenNames"]);
  const surname = first(doc?.surname, f.surname, f["MRZ.surname"]);
  const expiry = first(doc?.date_of_expiry, f.dateOfExpiry, f["MRZ.dateOfExpiry"]);
  return {
    recognised: doc?.status === "ok",
    document: doc?.document_name ?? null,
    country: first(doc?.issuing_state_code, f.issuingStateCode, f["MRZ.issuingStateCode"]),
    name: first(doc?.full_name, f.surnameAndGivenNames, [given, surname].filter(Boolean).join(" ")),
    number: first(doc?.document_number, f.documentNumber, f["MRZ.documentNumber"]),
    birth: first(doc?.date_of_birth, f.dateOfBirth, f["MRZ.dateOfBirth"]),
    expiry,
    expired: doc?.is_expired ?? (isPast(expiry) ? true : null),
    specimen: doc?.is_specimen ?? null,
    sex: first(doc?.sex, f.sex, f["MRZ.sex"]),
    nationality: first(doc?.nationality, f.nationality, f["MRZ.nationality"]),
    masked: doc?.pii_redacted === true,
  };
}

/** /documents/liveness scores, worst first: [{ key, label, score, flagged }]. A null score was not checked. */
export function livenessScores(res) {
  const flagged = new Set(res?.flagged ?? []);
  return Object.entries(res?.scores ?? {})
    .map(([key, score]) => ({ key, label: humanize(key), score, flagged: flagged.has(key) }))
    .sort((a, b) => (a.score ?? 2) - (b.score ?? 2));
}
