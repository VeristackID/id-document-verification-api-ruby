import { $, $$, api, esc, errorBox, rawBlock, initTabs, previewFileInputs, setSample } from "./common.js";
import { humanize, livenessScores, splitFields, summarize } from "/lib/parse.js";

const SAMPLES = [
  { label: "Nevada driver license", front: "doc-nv-license-front.jpg", back: "doc-nv-license-back.jpg" },
  { label: "US passport card", front: "doc-passport-card-front.jpg", back: "doc-passport-card-back.jpg" },
  { label: "US passport", front: "doc-passport.jpg" },
];
const SELFIE_SAMPLE = "selfie-sample.jpg";

initTabs();
previewFileInputs();

/* ------------------------------------------------------- sample pickers */
// data-sides names the inputs a sample fills (front, then back). For one-image tools
// (data-single), each side of a sample is its own button.
for (const box of $$(".docsamples")) {
  const form = box.closest("form");
  const [first, second] = box.dataset.sides.split(",");
  const items = box.dataset.single
    ? SAMPLES.flatMap((s) => [
        { label: `${s.label} (front)`, files: [s.front] },
        ...(s.back ? [{ label: `${s.label} (back)`, files: [s.back] }] : []),
      ])
    : SAMPLES.map((s) => ({ label: `${s.label}${s.back ? " (front + back)" : ""}`, files: [s.front, s.back] }));
  box.innerHTML = items.map((it, i) => `<button type="button" data-i="${i}">${esc(it.label)}</button>`).join("");
  box.addEventListener("click", async (e) => {
    const it = items[e.target.dataset.i];
    if (!it) return;
    await setSample(form[first], `/samples/${it.files[0]}`);
    if (second) {
      if (it.files[1]) await setSample(form[second], `/samples/${it.files[1]}`);
      else { form[second].value = ""; form[second].dispatchEvent(new Event("change")); }
    }
    if (box.dataset.selfie && !form.selfie.files.length) await setSample(form.selfie, `/samples/${SELFIE_SAMPLE}`);
  });
}

/** Post a form's files (and checked boxes) to an endpoint, with the button disabled. */
async function submit(form, out, path, render) {
  const btn = $(".btn", form);
  const fd = new FormData();
  for (const el of form.elements) {
    if (el.type === "file" && el.files[0]) fd.append(el.name, el.files[0]);
    if (el.type === "checkbox" && el.checked) fd.append(el.name, "true");
  }
  btn.disabled = true;
  out.innerHTML = '<p class="hint">Working... (documents take a few seconds)</p>';
  try {
    const r = await api(path, { body: fd });
    out.innerHTML = r.ok ? render(r.data, form) + rawBlock(r) : errorBox(r) + rawBlock(r);
  } finally {
    btn.disabled = false;
  }
}

const kv = (rows) =>
  rows.length ? `<table class="kv">${rows.map(([k, v]) => `<tr><td>${esc(k)}</td><td>${v}</td></tr>`).join("")}</table>` : "";
const fmt = (v) => esc(v).replace(/\n|\^/g, "<br>");
const thumbs = (form, names) =>
  `<div class="pages">${names.map((n) => form[n]?.files[0]).filter(Boolean).map((f) => `<img src="${URL.createObjectURL(f)}" alt="">`).join("")}</div>`;
const warnings = (list) => (list?.length ? `<div class="warn">${list.map((w) => esc(w)).join("<br>")}</div>` : "");

/* ----------------------------------------------------------------- read */
function renderDocument(doc) {
  const s = summarize(doc);
  if (!s.recognised) {
    return `<div class="summary bad"><b class="big">Not recognised</b><br>Try a sharper, straight-on photo with the whole document in frame.</div>`;
  }
  const badges = [
    s.expired === true ? '<span class="pill bad">Expired</span>' : s.expired === false ? '<span class="pill">Valid</span>' : "",
    s.specimen ? '<span class="pill gray">Specimen</span>' : "",
    s.masked ? '<span class="pill gray">Values masked</span>' : "",
  ].join(" ");
  const main = [
    ["Name", s.name],
    ["Document number", s.number],
    ["Date of birth", s.birth],
    ["Date of expiry", s.expiry],
    ["Sex", s.sex],
    ["Nationality", s.nationality],
  ].filter(([, v]) => v).map(([k, v]) => [k, fmt(v)]);
  const groups = Object.entries(splitFields(doc.fields))
    .filter(([, f]) => Object.keys(f).length)
    .map(([g, f]) => `<h3>${esc(g === "printed" ? "Printed fields" : g)}</h3>${kv(Object.entries(f).map(([k, v]) => [humanize(k), fmt(v)]))}`)
    .join("");
  return `<div class="summary"><b class="big">${esc(s.document)}</b>${s.country ? ` <small>${esc(s.country)}</small>` : ""}<br>${badges}</div>
    ${kv(main)}${groups}${warnings(doc.warnings)}`;
}

$("#read-form").addEventListener("submit", (e) => {
  e.preventDefault();
  submit(e.target, $("#read-out"), "/documents/read", (d, form) => thumbs(form, ["front", "back"]) + renderDocument(d));
});

/* ------------------------------------------------------------- liveness */
function renderLiveness(d) {
  const ok = d.decision === "genuine";
  const rows = livenessScores(d).map((s) => [
    s.label,
    s.score === null
      ? '<span class="pill gray">not checked</span>'
      : `<b>${s.score.toFixed(2)}</b> ${s.flagged ? '<span class="pill bad">flagged</span>' : ""}
         <div class="bar ${s.flagged ? "bad" : ""}"><i style="width:${s.score * 100}%"></i></div>`,
  ]);
  return `<div class="summary ${ok ? "" : "bad"}"><b class="big">${ok ? "Genuine document" : "Suspected attack"}</b>
      <br>Threshold ${esc(d.policy?.threshold)}. A higher score means that attack is less likely.</div>
    ${kv(rows)}${warnings(d.warnings)}`;
}

$("#liveness-form").addEventListener("submit", (e) => {
  e.preventDefault();
  submit(e.target, $("#liveness-out"), "/documents/liveness", (d, form) => thumbs(form, ["image"]) + renderLiveness(d));
});

/* --------------------------------------------------------------- verify */
const CHECK = { true: ["pass", "PASS"], false: ["fail", "FAIL"], null: ["skip", "n/a"] };
const TITLE = { pass: "Verified", review: "Needs review", fail: "Not verified" };

function renderVerify(d, form) {
  const checks = (d.checks ?? []).map((c) => {
    const [cls, text] = CHECK[c.passed] ?? CHECK.null;
    return [humanize(c.name), `<span class="check ${cls}">${text}</span> ${esc(c.detail ?? "")}`];
  });
  return `${thumbs(form, ["document_front", "document_back", "selfie"])}
    <div class="summary ${d.decision === "pass" ? "" : "bad"}"><b class="big">${esc(TITLE[d.decision] ?? d.decision)}</b>
      <br>Decision <b>${esc(d.decision)}</b>: fail if any check failed, review if a check could not run.</div>
    ${kv(checks)}
    ${d.document ? `<h3>Document</h3>${renderDocument(d.document)}` : ""}`;
}

$("#verify-form").addEventListener("submit", (e) => {
  e.preventDefault();
  submit(e.target, $("#verify-out"), "/verify", renderVerify);
});
