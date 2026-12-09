// Small helpers shared by the demo page.
export const $ = (s, el = document) => el.querySelector(s);
export const $$ = (s, el = document) => [...el.querySelectorAll(s)];
export const esc = (s) =>
  String(s ?? "").replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);

/** Call the local proxy (/api/...). Returns { ok, status, ms, data }. Never throws. */
export async function api(path, { method, body, json } = {}) {
  const t = performance.now();
  const init = { method: method ?? (body || json ? "POST" : "GET") };
  if (json !== undefined) {
    init.headers = { "content-type": "application/json" };
    init.body = JSON.stringify(json);
  } else if (body) init.body = body;
  try {
    const res = await fetch("/api" + path, init);
    const text = await res.text();
    let data;
    try { data = JSON.parse(text); } catch { data = text; }
    return { ok: res.ok, status: res.status, ms: Math.round(performance.now() - t), data: data === "" ? null : data };
  } catch (e) {
    return { ok: false, status: 0, ms: 0, data: { message: e.message } };
  }
}

/** Pretty JSON for display, with long strings (base64) shortened. */
export function rawJson(data) {
  return esc(
    JSON.stringify(data, (k, v) => (typeof v === "string" && v.length > 120 ? `${v.slice(0, 40)}... (${v.length} chars)` : v), 2),
  );
}

/**
 * Error code and message of a failed call. Face and document endpoints answer
 * {"error": {"code", "message"}, "request_id"}; others {"error": "code", "message"}.
 */
export function errorOf(r) {
  const e = r.data?.error;
  if (e && typeof e === "object") return { code: e.code ?? "", message: e.message ?? "Request failed" };
  return { code: typeof e === "string" ? e : "", message: r.data?.message || (typeof e === "string" && e) || "Request failed" };
}

/** Error box for a failed call, or "" when ok. */
export function errorBox(r) {
  if (r.ok) return "";
  const { code, message } = errorOf(r);
  return `<div class="summary bad"><b>Error ${r.status}</b> ${esc(code)}<br>${esc(message)}</div>`;
}

/** Collapsible raw response with timing. */
export function rawBlock(r) {
  return `<div class="meta">HTTP ${r.status} | ${r.ms} ms</div>
    <details><summary>Raw JSON response</summary><pre>${rawJson(r.data)}</pre></details>`;
}

/** Tabs: <nav id="tabs"><button data-tab="id"> + <section id="id">. */
export function initTabs(onShow) {
  $("#tabs").addEventListener("click", (e) => {
    const tab = e.target.dataset.tab;
    if (!tab) return;
    $$("#tabs button, main > section").forEach((el) => el.classList.remove("active"));
    e.target.classList.add("active");
    $("#" + tab).classList.add("active");
    onShow?.(tab);
  });
}

/** Show a thumbnail under each file input when a file is picked. */
export function previewFileInputs(root = document) {
  $$("input[type=file]", root).forEach((inp) => {
    if (inp.multiple) return;
    const img = document.createElement("img");
    img.className = "thumb";
    inp.after(img);
    inp.addEventListener("change", () => {
      const f = inp.files[0];
      img.style.display = f ? "block" : "none";
      if (f) img.src = URL.createObjectURL(f);
    });
  });
}

/** Put a sample image (URL) into a file input, as if the user picked it. */
export async function setSample(input, url) {
  const blob = await (await fetch(url)).blob();
  const dt = new DataTransfer();
  dt.items.add(new File([blob], url.split("/").pop(), { type: blob.type }));
  input.files = dt.files;
  input.dispatchEvent(new Event("change"));
}
