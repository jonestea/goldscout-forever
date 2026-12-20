// Tests der Web-Bewertungslogik (node tests/test_analysis.js)
const A = require("../web/analysis.js");
const results = [];
function check(cond, msg) { if (!cond) throw new Error("FAIL: " + msg); results.push("ok: " + msg); }

// [markt, min, menge, angebote, median14, tage, trend, verkauft/tag]
const stats = {
  "1": [600, 580, 40, 8, 1000, 14, -0.05, 12],     // klar günstig, verkauft sich -> Kaufen
  "2": [1000, 980, 40, 8, 1000, 14, 0, 12],         // Normalpreis -> nichts
  "3": [100, 100, 5, 1, 500, 2, null, 3],           // zu wenig Tage
  "4": [600, 580, 40, 8, 1000, 14, -0.05, 0],       // günstig, aber verkauft sich nicht -> kein Kauf
  "5": [1000, 950, 40, 8, 2000, 14, -0.45, 10],     // neues, tieferes Preisniveau -> kein Kauf
  "6": [1400, 1350, 20, 4, 1000, 14, 0.3, 6],       // teuer -> jetzt verkaufen
  "7": [1720, 1700, 5, 2, 1720, 1, null, 1],        // Red Dragonscale: Händler 15s
};
const buy = A.buyList(stats).map(e => e.id);
check(buy.includes("1"), "Kaufen: günstiges Item mit Verkäufen");
check(!buy.includes("2") && !buy.includes("3"), "Kaufen: kein Vorschlag bei Normalpreis oder zu wenig Daten");
check(!buy.includes("4"), "Kaufen: nichts, was sich nicht verkauft");
check(!buy.includes("5"), "Kaufen: neues Preisniveau ist kein Schnäppchen");

check(A.sellTip(stats["7"], 1500).tag === "Händler", "Verkaufen: Händler bei knappem AH-Vorsprung");
check(A.sellTip(stats["3"], 0).tag === "Noch offen", "Verkaufen: Noch offen ohne Verlauf");
check(A.sellTip(stats["6"], 0).tag === "Jetzt!", "Verkaufen: Jetzt! bei Hochpreis");
check(A.sellTip(stats["2"], 0).tag === "Verkaufen", "Verkaufen: normaler Preis mit Median-Begründung");
check(A.sellTip(stats["1"], 0).tag === "Halten", "Verkaufen: Halten, wenn verramscht wird");
check(A.sellTip([null, null, 0, 0, 1000, 14, 0, 1], 0).tag === "Kein Angebot", "Verkaufen: kein aktuelles Angebot");

check(A.sellNow(stats).map(e => e.id).join() === "6", "Jetzt verkaufen: nur Hochpreis mit Nachfrage");
const mv = A.movers(stats).map(e => e.id);
check(mv.includes("6") && mv.includes("5"), "Trends: steigend und fallend erkannt");

check(A.suggestPrice(stats["2"]).price === 979, "Preisempfehlung: 1 Kupfer unterbieten");
check(A.suggestPrice(stats["1"]).price === 950, "Preisempfehlung: bei Ramsch knapp unter Median");
check(A.money(12345) === "1g 23s" && A.money(512) === "5s 12c" && A.money(7) === "7c", "Geldformat");

const ranked = A.rankHouses({ "110": { "1": [0, 900, 0, 0, 0, 0, 0, 0] }, "113": { "1": [0, 600, 0, 0, 0, 0, 0, 0] } }, "1", 610);
check(ranked[0].house === "113", "Haus-Finder: nächster Preis zuerst");

console.log(results.join("\n"));
console.log("ALLE WEB-TESTS OK");
