// GoldScout Web – Bewertungslogik (läuft im Browser und in Node für Tests).
// Grundsatz wie im Addon: nur empfehlen, was die Daten hergeben.
(function (root) {
  "use strict";

  // Spalten in stats.json
  const M = 0, N = 1, Q = 2, L = 3, B = 4, D = 5, T = 6, S = 7;
  const AH_CUT = 0.05;

  const DEFAULTS = {
    minDiscount: 0.20,   // Kaufen: mind. 20 % unter Median
    minProfit: 200,      // mind. 2 Silber Gewinn pro Stück nach Gebühr
    minDays: 4,          // mind. 4 Tage Verlauf
    minSold: 1,          // mind. 1 verkaufte Einheit pro Tag (sonst bleibt man drauf sitzen)
    vendorMargin: 0.15,  // AH muss nach Gebühr ≥ 15 % mehr bringen als der Händler
  };

  function money(c) {
    if (c === null || c === undefined || isNaN(c)) return "–";
    c = Math.round(c);
    const neg = c < 0; if (neg) c = -c;
    const g = Math.floor(c / 10000), s = Math.floor((c % 10000) / 100), cu = c % 100;
    let out;
    if (g > 0) out = `${g}g ${String(s).padStart(2, "0")}s`;
    else if (s > 0) out = `${s}s ${String(cu).padStart(2, "0")}c`;
    else out = `${cu}c`;
    return (neg ? "-" : "") + out;
  }

  function pct(x) {
    if (x === null || x === undefined) return "–";
    const p = Math.round(x * 100);
    return (p > 0 ? "+" : "") + p + " %";
  }

  const enough = (s, set) => s[B] !== null && s[D] >= set.minDays;
  const falling = (s) => s[T] !== null && s[T] < -0.15;

  // Wiederverkaufspreis: bei fallendem Preis nicht mit altem Median rechnen
  function resalePrice(s) {
    if (falling(s)) return Math.min(s[B], s[B] * (1 + s[T]));
    return s[B];
  }

  // Empfohlener Einstellpreis
  function suggestPrice(s) {
    const ref = s[B] || s[M];
    if (!ref) return null;
    if (s[N] !== null && s[N] >= ref * 0.85) return { price: Math.max(1, s[N] - 1), how: "1 Kupfer unter dem günstigsten Angebot" };
    return { price: Math.floor(ref * 0.95), how: "knapp unter Median – gerade wird verramscht" };
  }

  // Kaufen / Flippen
  function buyList(stats, set) {
    set = Object.assign({}, DEFAULTS, set);
    const out = [];
    for (const id in stats) {
      const s = stats[id];
      if (s[M] === null || !enough(s, set) || s[M] <= 0) continue;
      const discount = 1 - s[M] / s[B];
      const profit = resalePrice(s) * (1 - AH_CUT) - s[M];
      const sold = s[S];
      if (discount < set.minDiscount || profit < set.minProfit) continue;
      if (sold === null || sold < set.minSold) continue;
      const presence = Math.min(1, s[D] / 14);
      const score = profit * Math.sqrt(Math.min(sold, 100)) * presence * (falling(s) ? 0.4 : 1);
      const why = [
        `Jetzt ${money(s[M])}, sonst ${money(s[B])} (${pct(-discount)})`,
        `Gewinn nach 5 % Gebühr: ~${money(profit)} pro Stück`,
        `Verkauft sich ~${fmtNum(sold)}× pro Tag, ${s[Q]} Stück im Angebot`,
      ];
      if (falling(s)) why.push(`Achtung: Preis fällt (${pct(s[T])}) – gerechnet mit dem gefallenen Preis`);
      out.push({ id, score, discount, profit, sold, warn: falling(s), why });
    }
    out.sort((a, b) => b.score - a.score);
    return out;
  }

  // Bewertung eines Items für den Verkauf
  function sellTip(s, vendor, set) {
    set = Object.assign({}, DEFAULTS, set);
    if (!s || s[M] === null) return { tag: "Kein Angebot", prio: 9, why: ["Gerade nicht im Auktionshaus – kein aktueller Preis."] };
    const sp = suggestPrice(s);
    const price = sp ? sp.price : s[M];
    const net = price * (1 - AH_CUT);
    let r;
    if (vendor > 0 && net < vendor * (1 + set.vendorMargin)) {
      r = { tag: "Händler", prio: 3, why: [net < vendor
        ? `Händler zahlt ${money(vendor)}, das AH nach Gebühr nur ~${money(net)}.`
        : `Händler zahlt ${money(vendor)} sicher, das AH nach Gebühr ~${money(net)} (nur ${pct(net / vendor - 1)} mehr) – lohnt Gebühr und Risiko nicht.`] };
    } else if (!enough(s, set)) {
      r = { tag: "Noch offen", prio: 6, why: [`Erst ${s[D]} von ${set.minDays} nötigen Tagen Preisverlauf – noch keine Bewertung möglich.`] };
    } else if (s[M] >= s[B] * 1.15) {
      r = { tag: "Jetzt!", prio: 1, why: [`Aktuell ${money(s[M])}, Median ${money(s[B])} (${pct(s[M] / s[B] - 1)}) – guter Moment.`] };
    } else if (s[N] < s[B] * 0.85) {
      r = { tag: "Halten", prio: 5, why: [`Gerade verramscht: ab ${money(s[N])}, normal ${money(s[B])} – lieber später verkaufen.`] };
    } else if (falling(s)) {
      r = { tag: "Bald", prio: 4, why: [`Preis fällt (${pct(s[T])}) – nicht zu lange warten.`] };
    } else {
      r = { tag: "Verkaufen", prio: 2, why: [`Aktuell ${money(s[M])}, Median ${money(s[B])} (${pct(s[M] / s[B] - 1)}) – normaler Preis.`] };
    }
    if (r.prio !== 3 && sp) r.why.push(`Empfohlen: ${money(sp.price)} pro Stück (${sp.how})`);
    if (s[S] !== null) r.why.push(`Verkauft sich ~${fmtNum(s[S])}× pro Tag`);
    r.price = price;
    return r;
  }

  // Gerade teuer – wer es hat, sollte jetzt verkaufen
  function sellNow(stats, set) {
    set = Object.assign({}, DEFAULTS, set);
    const out = [];
    for (const id in stats) {
      const s = stats[id];
      if (s[M] === null || !enough(s, set) || s[M] < s[B] * 1.15) continue;
      if (s[S] === null || s[S] < set.minSold) continue;
      const gain = s[M] - s[B];
      out.push({ id, score: gain * Math.sqrt(Math.min(s[S], 100)), gain, why: [
        `Aktuell ${money(s[M])}, Median ${money(s[B])} (${pct(s[M] / s[B] - 1)})`,
        `Verkauft sich ~${fmtNum(s[S])}× pro Tag – Nachfrage ist da`,
      ] });
    }
    out.sort((a, b) => b.score - a.score);
    return out;
  }

  // Trends: größte Bewegungen
  function movers(stats, set) {
    set = Object.assign({}, DEFAULTS, set);
    const out = [];
    for (const id in stats) {
      const s = stats[id];
      if (s[T] === null || s[D] < set.minDays || Math.abs(s[T]) < 0.10) continue;
      const activity = s[S] !== null ? s[S] : (s[Q] || 0) / 10;
      if (activity < 0.5) continue;
      let hint;
      if (s[T] > 0.25) hint = "Steigt stark – Bestände jetzt verkaufen, nicht mehr einkaufen.";
      else if (s[T] > 0) hint = "Steigt – wer es farmt, sollte jetzt einstellen.";
      else if (s[T] < -0.25) hint = "Fällt stark – nicht einkaufen, bis es sich fängt.";
      else hint = "Fällt leicht – evtl. bald guter Einstiegspunkt.";
      out.push({ id, score: Math.abs(s[T]) * Math.sqrt(Math.min(activity, 100)), trend: s[T], why: [hint] });
    }
    out.sort((a, b) => b.score - a.score);
    return out;
  }

  // Welches Haus ist meins? Häuser nach Nähe zum im Spiel gesehenen Preis sortieren
  function rankHouses(statsByHouse, itemId, seenPrice) {
    const out = [];
    for (const hid in statsByHouse) {
      const s = statsByHouse[hid] && statsByHouse[hid][itemId];
      if (!s || s[N] === null) continue;
      out.push({ house: hid, min: s[N], diff: Math.abs(s[N] - seenPrice) / Math.max(seenPrice, 1) });
    }
    out.sort((a, b) => a.diff - b.diff);
    return out;
  }

  function fmtNum(x) {
    if (x === null || x === undefined) return "–";
    return x >= 10 ? String(Math.round(x)) : String(Math.round(x * 10) / 10).replace(".", ",");
  }

  const api = { DEFAULTS, COL: { M, N, Q, L, B, D, T, S }, money, pct, fmtNum, suggestPrice,
                buyList, sellTip, sellNow, movers, rankHouses };
  if (typeof module !== "undefined" && module.exports) module.exports = api;
  else root.GSA = api;
})(this);
