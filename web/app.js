// GoldScout Web – Oberfläche
(function () {
  "use strict";
  const A = window.GSA, C = A.COL;
  const $ = (id) => document.getElementById(id);
  const DATA = "data/";
  const PAGE = 100;

  // ---------------------------------------------------------------------------
  // Zustand (Auswahl im Browser merken; Speicher kann fehlen)
  // ---------------------------------------------------------------------------
  const store = {
    get(k, d) { try { const v = localStorage.getItem("gs." + k); return v === null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem("gs." + k, JSON.stringify(v)); } catch (e) { /* egal */ } },
  };
  const state = {
    region: null, house: null, view: store.get("view", "buy"),
    meta: null, houses: [], items: {}, stats: {}, deals: [], statsDay: null,
    settings: Object.assign({}, A.DEFAULTS, store.get("settings", {})),
    rows: [], shown: PAGE, sort: null, selected: null, charts: {},
  };

  // ---------------------------------------------------------------------------
  // Hilfen
  // ---------------------------------------------------------------------------
  async function fetchJSON(path) {
    const r = await fetch(DATA + path, { cache: "no-cache" });
    if (!r.ok) throw new Error(path + ": " + r.status);
    return r.json();
  }
  function esc(s) { return String(s).replace(/[&<>"']/g, (ch) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[ch])); }

  function moneyHTML(c) {
    if (c === null || c === undefined || isNaN(c)) return '<span class="muted">–</span>';
    c = Math.round(c);
    const neg = c < 0; if (neg) c = -c;
    const g = Math.floor(c / 10000), s = Math.floor((c % 10000) / 100), cu = c % 100;
    const parts = [];
    if (g) parts.push(`<span class="coin g">${g}</span>`);
    if (g || s) parts.push(`<span class="coin s">${g ? String(s).padStart(2, "0") : s}</span>`);
    if (!g) parts.push(`<span class="coin c">${s ? String(cu).padStart(2, "0") : cu}</span>`);
    return `<span class="money" aria-label="${A.money(neg ? -c : c)}">${neg ? "−" : ""}${parts.join("")}</span>`;
  }
  function trendHTML(t) {
    if (t === null || t === undefined) return '<span class="muted">–</span>';
    return `<span class="${t >= 0 ? "up" : "down"}">${A.pct(t)}</span>`;
  }
  function itemName(id) { const it = state.items[id]; return (it && it[0]) || `Item ${id}`; }
  function itemHTML(id, flag) {
    const it = state.items[id] || [];
    return `<span class="item-name q-${esc(it[1] || "COMMON")}">${esc(itemName(id))}</span>${flag ? '<span class="flag" title="Preis fällt">fällt</span>' : ""}`;
  }
  function ago(ts) {
    const min = Math.round((Date.now() / 1000 - ts) / 60);
    if (min < 2) return "gerade eben";
    if (min < 90) return `vor ${min} Minuten`;
    if (min < 48 * 60) return `vor ${Math.round(min / 60)} Stunden`;
    return `vor ${Math.round(min / 1440)} Tagen`;
  }
  function houseLabel(h) {
    const n = h.auctions ? h.auctions.toLocaleString("de-DE") + " Angebote" : "leer";
    return `${h.faction} – Haus ${h.id} (${n})`;
  }

  // ---------------------------------------------------------------------------
  // Ansichten
  // ---------------------------------------------------------------------------
  const VIEWS = {
    buy: {
      title: "Einkaufen",
      intro: "Items, die gerade deutlich unter ihrem 14-Tage-Median liegen und sich trotzdem regelmäßig verkaufen. Gewinn ist nach 5 % Auktionsgebühr gerechnet.",
      empty: "Gerade keine Kaufgelegenheit über deinen Schwellen. Empfehlungen gibt es ab 4 Tagen Preisverlauf.",
      cols: [
        { key: "name", label: "Item" },
        { key: "now", label: "Jetzt", money: true },
        { key: "base", label: "Normal", money: true },
        { key: "profit", label: "Gewinn/Stk", money: true },
        { key: "sold", label: "Verkäufe/Tag" },
        { key: "trend", label: "Trend" },
      ],
      rows() {
        return A.buyList(state.stats, state.settings).map((e) => {
          const s = state.stats[e.id];
          return { id: e.id, flag: e.warn, why: e.why, v: { name: itemName(e.id), now: s[C.M], base: s[C.B], profit: e.profit, sold: s[C.S], trend: s[C.T], score: e.score } };
        });
      },
      defaultSort: "score",
    },
    sell: {
      title: "Verkaufen",
      intro: "Diese Items sind gerade deutlich teurer als sonst und werden gekauft. Wer sie hat, sollte jetzt einstellen. Für ein bestimmtes Item oben den Namen eingeben.",
      empty: "Gerade ist nichts auffällig teuer. Für ein einzelnes Item oben den Namen eingeben.",
      cols: [
        { key: "name", label: "Item" },
        { key: "now", label: "Jetzt", money: true },
        { key: "base", label: "Normal", money: true },
        { key: "gain", label: "Mehr als sonst", money: true },
        { key: "sold", label: "Verkäufe/Tag" },
      ],
      rows() {
        return A.sellNow(state.stats, state.settings).map((e) => {
          const s = state.stats[e.id];
          return { id: e.id, why: e.why, v: { name: itemName(e.id), now: s[C.M], base: s[C.B], gain: e.gain, sold: s[C.S], score: e.score } };
        });
      },
      defaultSort: "score",
    },
    trends: {
      title: "Trends",
      intro: "Die größten Preisbewegungen: letzte drei Tage gegen die Tage davor.",
      empty: "Noch keine deutlichen Bewegungen. Trends brauchen mindestens 4 Tage Preisverlauf.",
      cols: [
        { key: "name", label: "Item" },
        { key: "now", label: "Markt", money: true },
        { key: "trend", label: "Trend" },
        { key: "sold", label: "Verkäufe/Tag" },
        { key: "hint", label: "Was tun", text: true },
      ],
      rows() {
        return A.movers(state.stats, state.settings).map((e) => {
          const s = state.stats[e.id];
          return { id: e.id, why: e.why, v: { name: itemName(e.id), now: s[C.M], trend: e.trend, sold: s[C.S], hint: e.why[0], score: e.score } };
        });
      },
      defaultSort: "score",
    },
    deals: {
      title: "Schnäppchen",
      intro: "Einzelne Angebote aus dem letzten Abruf, die unter 60 % des üblichen Preises liegen. Wer schnell ist, kauft sie und stellt sie zum Normalpreis wieder ein.",
      empty: "Im letzten Abruf gab es keine Angebote weit unter Normalpreis.",
      cols: [
        { key: "name", label: "Item" },
        { key: "price", label: "Ab", money: true },
        { key: "qty", label: "Menge" },
        { key: "base", label: "Normal", money: true },
        { key: "profit", label: "Gewinn gesamt", money: true },
      ],
      rows() {
        return state.deals.map((d) => ({
          id: d.item,
          why: [`${d.qty} Stück für durchschnittlich ${A.money(d.avg)} – normal ${A.money(d.base)}`],
          v: { name: itemName(d.item), price: d.price, qty: d.qty, base: d.base, profit: d.profit, score: d.profit },
        }));
      },
      defaultSort: "profit",
    },
    farm: {
      title: "Farmen",
      intro: "",
      empty: "",
      cols: [],
      rows() { return []; },
    },
  };

  // ---------------------------------------------------------------------------
  // Tabelle
  // ---------------------------------------------------------------------------
  function render() {
    const view = VIEWS[state.view];
    document.querySelectorAll(".tab").forEach((b) => b.toggleAttribute("aria-current", b.dataset.view === state.view));
    document.querySelectorAll(".tab").forEach((b) => { if (b.dataset.view === state.view) b.setAttribute("aria-current", "page"); });
    $("view-title").textContent = view.title;
    $("sell-check").hidden = state.view !== "sell";
    $("settings-toggle").hidden = state.view === "farm" || state.view === "deals";

    const thead = $("table").querySelector("thead"), tbody = $("table").querySelector("tbody");
    if (state.view === "farm") {
      $("view-intro").innerHTML = 'Für Farm-Bewertungen mit Gold pro Stunde, Camps und Laufwegen gibt es bereits ein sehr gutes Werkzeug: <a href="https://github.com/SuperNerdEric/wow-forever-grinding-spots" rel="noopener">Forever Grinding Spots</a>. GoldScout ergänzt hier demnächst eine Liste mit Gold pro Kill aus den Dropraten von <a href="https://github.com/valcheffnet/DropTables" rel="noopener">Forever Drop Tables</a> und dem Preisverlauf deines Auktionshauses.';
      thead.innerHTML = tbody.innerHTML = "";
      $("empty").hidden = true; $("more").hidden = true;
      return;
    }
    $("view-intro").textContent = view.intro;

    if (!state.rowsFor || state.rowsFor !== state.view + state.house) {
      state.rows = view.rows();
      state.rowsFor = state.view + state.house;
      state.sort = { key: view.defaultSort, dir: -1 };
    }
    const { key, dir } = state.sort;
    state.rows.sort((a, b) => {
      const x = a.v[key], y = b.v[key];
      if (typeof x === "string" || typeof y === "string") return dir * String(x).localeCompare(String(y), "de");
      return dir * ((x ?? -Infinity) - (y ?? -Infinity));
    });

    thead.innerHTML = "<tr>" + view.cols.map((c) => {
      const s = state.sort.key === c.key ? (state.sort.dir < 0 ? "descending" : "ascending") : "none";
      return `<th scope="col" data-key="${c.key}" aria-sort="${s}" tabindex="0">${c.label}</th>`;
    }).join("") + "</tr>";

    tbody.innerHTML = state.rows.slice(0, state.shown).map((r) => {
      const cells = view.cols.map((c) => {
        const v = r.v[c.key];
        if (c.key === "name") return `<td>${itemHTML(r.id, r.flag)}</td>`;
        if (c.money) return `<td>${moneyHTML(v)}</td>`;
        if (c.key === "trend") return `<td>${trendHTML(v)}</td>`;
        if (c.key === "sold") return `<td>${v === null || v === undefined ? '<span class="muted">–</span>' : A.fmtNum(v)}</td>`;
        if (c.text) return `<td class="hint">${esc(v || "")}</td>`;
        return `<td>${v ?? ""}</td>`;
      }).join("");
      return `<tr data-id="${esc(r.id)}" title="${esc((r.why || []).join("\n"))}" class="${r.id === state.selected ? "selected" : ""}">${cells}</tr>`;
    }).join("");

    $("empty").hidden = state.rows.length > 0;
    $("empty").textContent = view.empty;
    $("more").hidden = state.rows.length <= state.shown;
  }

  // ---------------------------------------------------------------------------
  // Detail mit Diagramm
  // ---------------------------------------------------------------------------
  const VERDICT = { buy: "Kaufen", deals: "Schnäppchen kaufen", trends: null, sell: null };

  async function showDetail(id, row) {
    state.selected = id;
    const s = state.stats[id];
    const it = state.items[id] || [];
    const vendor = it[2] || 0;
    const tip = A.sellTip(s, vendor, state.settings);
    // Bewertung passend zur Ansicht: aus Käufersicht in "Einkaufen"/"Schnäppchen", sonst Verkäufersicht
    const buyTitle = row && VERDICT[state.view];
    const main = buyTitle
      ? `<div class="verdict"><strong>${esc(buyTitle)}</strong>${row.why.map((w) => `<p>${esc(w)}</p>`).join("")}</div>
         <div class="verdict second"><strong>Falls du es schon hast: ${esc(tip.tag)}</strong><p>${esc(tip.why[0])}</p></div>`
      : `<div class="verdict"><strong>${esc(tip.tag)}</strong>${tip.why.map((w) => `<p>${esc(w)}</p>`).join("")}</div>`;
    const facts = s ? [
      ["Günstigstes Angebot", moneyHTML(s[C.N])],
      ["Marktpreis jetzt", moneyHTML(s[C.M])],
      ["Median 14 Tage", s[C.B] !== null ? moneyHTML(s[C.B]) : `<span class="muted">erst ${s[C.D]} Tage Daten</span>`],
      ["Trend", trendHTML(s[C.T])],
      ["Im Angebot", s[C.Q] !== null ? `${s[C.Q]} Stück in ${s[C.L]} Angeboten` : "–"],
      ["Verkäufe pro Tag", s[C.S] !== null ? "~" + A.fmtNum(s[C.S]) : '<span class="muted">noch unbekannt</span>'],
      ["Händlerpreis", vendor ? moneyHTML(vendor) : '<span class="muted">–</span>'],
    ] : [];
    $("detail-body").innerHTML = `
      <h3><a class="q-${esc(it[1] || "COMMON")}" href="https://www.wowhead.com/forever/item=${encodeURIComponent(id)}" rel="noopener" target="_blank">${esc(itemName(id))}</a></h3>
      ${main}
      <dl class="facts">${facts.map(([k, v]) => `<dt>${k}</dt><dd>${v}</dd>`).join("")}</dl>
      <p class="chart-title">Preisverlauf</p>
      <div id="chart-box"><p class="muted">Lädt …</p></div>`;
    $("detail").hidden = false;
    render();
    try {
      const shard = Number(id) % 64;
      const key = `${state.region}/${state.house}/${shard}`;
      if (!state.charts[key]) state.charts[key] = await fetchJSON(`${state.region}/${state.house}/chart/${shard}.json`);
      if (state.selected === id) $("chart-box").innerHTML = chartSVG(state.charts[key][id] || []);
    } catch (e) {
      $("chart-box").innerHTML = '<p class="muted">Verlauf konnte nicht geladen werden.</p>';
    }
  }

  function chartSVG(rows) {
    if (rows.length < 2) return '<p class="muted">Für ein Diagramm braucht es mindestens zwei Tage Daten.</p>';
    const W = 380, H = 190, P = { l: 52, r: 8, t: 10, b: 24 };
    const days = rows.map((r) => r[0]);
    const d0 = Math.min(...days), d1 = Math.max(...days);
    const prices = rows.flatMap((r) => [r[1], r[2]]).filter((x) => x > 0);
    let lo = Math.min(...prices), hi = Math.max(...prices);
    if (hi === lo) { hi *= 1.1; lo *= 0.9; }
    const maxSold = Math.max(1, ...rows.map((r) => r[4] || 0));
    const x = (d) => P.l + (d1 === d0 ? 0 : (d - d0) / (d1 - d0)) * (W - P.l - P.r);
    const y = (v) => P.t + (1 - (v - lo) / (hi - lo)) * (H - P.t - P.b);
    const path = (idx) => rows.filter((r) => r[idx] > 0).map((r, i) => `${i ? "L" : "M"}${x(r[0]).toFixed(1)},${y(r[idx]).toFixed(1)}`).join("");
    const bw = Math.max(2, (W - P.l - P.r) / rows.length * 0.6);
    const bars = rows.map((r) => {
      const h = (r[4] || 0) / maxSold * (H - P.t - P.b) * 0.35;
      return `<rect class="sold" x="${(x(r[0]) - bw / 2).toFixed(1)}" y="${(H - P.b - h).toFixed(1)}" width="${bw.toFixed(1)}" height="${h.toFixed(1)}"/>`;
    }).join("");
    const ticks = [hi, (hi + lo) / 2, lo].map((v) => `<line class="grid" x1="${P.l}" x2="${W - P.r}" y1="${y(v).toFixed(1)}" y2="${y(v).toFixed(1)}"/><text x="${P.l - 6}" y="${(y(v) + 4).toFixed(1)}" text-anchor="end">${A.money(v)}</text>`).join("");
    const fmtDay = (d) => new Date(d * 86400000).toLocaleDateString("de-DE", { day: "2-digit", month: "2-digit" });
    return `<svg class="chart" viewBox="0 0 ${W} ${H}" role="img" aria-label="Preisverlauf der letzten ${rows.length} Tage">
      ${ticks}${bars}
      <path class="mn" d="${path(2)}"/><path class="mk" d="${path(1)}"/>
      <text x="${P.l}" y="${H - 6}">${fmtDay(d0)}</text><text x="${W - P.r}" y="${H - 6}" text-anchor="end">${fmtDay(d1)}</text>
    </svg>
    <div class="legend"><span class="l-mk">Marktpreis</span><span class="l-mn">Tiefstpreis</span><span class="l-sold">Verkäufe</span></div>`;
  }

  // ---------------------------------------------------------------------------
  // Daten laden
  // ---------------------------------------------------------------------------
  function setStatus(html) { $("status").innerHTML = html; }

  async function loadHouse() {
    store.set("house", state.house);
    state.rowsFor = null; state.selected = null; $("detail").hidden = true; state.shown = PAGE;
    setStatus("Lade Marktdaten …");
    try {
      const [st, dl] = await Promise.all([
        fetchJSON(`${state.region}/${state.house}/stats.json`),
        fetchJSON(`${state.region}/${state.house}/deals.json`).catch(() => ({ deals: [] })),
      ]);
      state.stats = st.items; state.deals = dl.deals || []; state.statsDay = st.day;
      const maxDays = Object.values(st.items).reduce((m, s) => Math.max(m, s[C.D] || 0), 0) + 1;
      const need = state.settings.minDays;
      setStatus(`<strong>${Object.keys(st.items).length.toLocaleString("de-DE")} Items</strong>, aktualisiert ${ago(st.updated)}. ` +
        (maxDays < need ? `Preisverlauf: Tag ${maxDays} von ${need} – volle Empfehlungen ab Tag ${need}.` : `Preisverlauf: ${Math.min(maxDays, 30)} Tage.`));
    } catch (e) {
      state.stats = {}; state.deals = [];
      setStatus("Für dieses Auktionshaus gibt es noch keine Daten. Nach dem nächsten stündlichen Abruf erscheinen sie hier.");
    }
    fillNames();
    render();
  }

  function fillNames() {
    const names = Object.keys(state.stats).map((id) => itemName(id)).filter((n) => !n.startsWith("Item ")).sort((a, b) => a.localeCompare(b, "en"));
    $("item-names").innerHTML = [...new Set(names)].map((n) => `<option value="${esc(n)}">`).join("");
  }

  function idByName(name) {
    name = name.trim().toLowerCase();
    for (const id in state.stats) if (itemName(id).toLowerCase() === name) return id;
    for (const id in state.items) if ((state.items[id][0] || "").toLowerCase() === name) return id;
    return null;
  }

  async function loadRegion() {
    store.set("region", state.region);
    const [h, it] = await Promise.all([fetchJSON(`${state.region}/houses.json`), fetchJSON(`${state.region}/items.json`).catch(() => ({}))]);
    state.houses = h.houses.filter((x) => x.auctions > 0);
    state.items = it;
    const sel = $("house");
    sel.innerHTML = ["Allianz", "Horde", "Blackwater"].map((f) => {
      const hs = state.houses.filter((x) => x.faction === f);
      return hs.length ? `<optgroup label="${f}">${hs.map((x) => `<option value="${x.id}">${esc(houseLabel(x))}</option>`).join("")}</optgroup>` : "";
    }).join("");
    const saved = String(store.get("house", ""));
    state.house = state.houses.some((x) => String(x.id) === saved) ? saved : String(state.houses[0] ? state.houses[0].id : "");
    sel.value = state.house;
    if (!saved) setTimeout(() => $("house-dialog").showModal && $("house-dialog").showModal(), 300);
    await loadHouse();
  }

  async function init() {
    applySettingsToForm();
    try {
      state.meta = await fetchJSON("meta.json");
    } catch (e) {
      setStatus("Noch keine Marktdaten vorhanden. Sobald der stündliche Abruf zum ersten Mal gelaufen ist, erscheinen sie hier.");
      render();
      return;
    }
    $("region").innerHTML = state.meta.regions.map((r) => `<option value="${r}">${r.toUpperCase()}</option>`).join("");
    const saved = store.get("region", state.meta.regions[0]);
    state.region = state.meta.regions.includes(saved) ? saved : state.meta.regions[0];
    $("region").value = state.region;
    await loadRegion();
  }

  // ---------------------------------------------------------------------------
  // Einstellungen
  // ---------------------------------------------------------------------------
  function applySettingsToForm() {
    $("set-discount").value = Math.round(state.settings.minDiscount * 100);
    $("set-profit").value = state.settings.minProfit / 100;
    $("set-sold").value = state.settings.minSold;
  }
  function readSettings() {
    const d = parseFloat($("set-discount").value), p = parseFloat($("set-profit").value), s = parseFloat($("set-sold").value);
    if (!isNaN(d)) state.settings.minDiscount = d / 100;
    if (!isNaN(p)) state.settings.minProfit = Math.round(p * 100);
    if (!isNaN(s)) state.settings.minSold = s;
    store.set("settings", { minDiscount: state.settings.minDiscount, minProfit: state.settings.minProfit, minSold: state.settings.minSold });
    state.rowsFor = null; render();
  }

  // ---------------------------------------------------------------------------
  // Haus-Finder
  // ---------------------------------------------------------------------------
  async function runHouseFinder() {
    const out = $("hf-result");
    const id = idByName($("hf-item").value);
    const price = (+$("hf-g").value || 0) * 10000 + (+$("hf-s").value || 0) * 100 + (+$("hf-c").value || 0);
    if (!id) { out.innerHTML = '<p class="muted">Item nicht gefunden – bitte den englischen Namen aus der Vorschlagsliste wählen.</p>'; return; }
    if (!price) { out.innerHTML = '<p class="muted">Bitte den Preis eintragen, den du im Spiel siehst.</p>'; return; }
    out.innerHTML = '<p class="muted">Vergleiche Häuser …</p>';
    const byHouse = {};
    await Promise.all(state.houses.map(async (h) => {
      try { byHouse[h.id] = (await fetchJSON(`${state.region}/${h.id}/stats.json`)).items; } catch (e) { /* Haus ohne Daten */ }
    }));
    const ranked = A.rankHouses(byHouse, id, price).slice(0, 4);
    if (!ranked.length) { out.innerHTML = '<p class="muted">Dieses Item wird gerade in keinem Haus angeboten. Probier ein anderes.</p>'; return; }
    out.innerHTML = "<ol>" + ranked.map((r) => {
      const h = state.houses.find((x) => String(x.id) === String(r.house));
      return `<li><button type="button" class="link-button" data-pick="${r.house}">${esc(houseLabel(h))}</button> – günstigstes Angebot ${A.money(r.min)}</li>`;
    }).join("") + "</ol><p class=\"muted\">Passt das oberste? Dann anklicken. Bei knappem Ergebnis ein zweites Item prüfen.</p>";
  }

  // ---------------------------------------------------------------------------
  // Ereignisse
  // ---------------------------------------------------------------------------
  document.querySelector(".ledger-tabs").addEventListener("click", (e) => {
    const b = e.target.closest(".tab"); if (!b) return;
    state.view = b.dataset.view; store.set("view", state.view); state.shown = PAGE; state.rowsFor = null;
    $("detail").hidden = true; state.selected = null;
    render();
  });
  $("table").addEventListener("click", (e) => {
    const th = e.target.closest("th");
    if (th) {
      const k = th.dataset.key;
      state.sort = { key: k, dir: state.sort.key === k ? -state.sort.dir : (k === "name" ? 1 : -1) };
      render(); return;
    }
    const tr = e.target.closest("tr[data-id]");
    if (tr) showDetail(tr.dataset.id, state.rows.find((r) => r.id === tr.dataset.id));
  });
  $("table").addEventListener("keydown", (e) => { if (e.key === "Enter" && e.target.matches("th")) e.target.click(); });
  $("more").addEventListener("click", () => { state.shown += PAGE; render(); });
  $("detail-close").addEventListener("click", () => { $("detail").hidden = true; state.selected = null; render(); });
  $("region").addEventListener("change", (e) => { state.region = e.target.value; loadRegion(); });
  $("house").addEventListener("change", (e) => { state.house = e.target.value; loadHouse(); });
  $("settings-toggle").addEventListener("click", () => {
    const f = $("settings"); f.hidden = !f.hidden; $("settings-toggle").setAttribute("aria-expanded", String(!f.hidden));
  });
  $("settings").addEventListener("change", readSettings);
  $("settings-reset").addEventListener("click", () => { state.settings = Object.assign({}, A.DEFAULTS); applySettingsToForm(); readSettings(); });
  $("sell-search").addEventListener("change", (e) => { const id = idByName(e.target.value); if (id) showDetail(id); });
  $("find-house").addEventListener("click", () => $("house-dialog").showModal());
  $("hf-run").addEventListener("click", runHouseFinder);
  $("hf-result").addEventListener("click", (e) => {
    const b = e.target.closest("[data-pick]"); if (!b) return;
    state.house = b.dataset.pick; $("house").value = state.house; $("house-dialog").close(); loadHouse();
  });

  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !$("detail").hidden && !$("house-dialog").open) $("detail-close").click();
  });

  init();
})();
