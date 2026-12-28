/* La Caserne, maquette cliquable. Aucun appel réseau, aucune base de données. */
{
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const esc = s => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const lire = k => { try { return localStorage.getItem(k) } catch { return null } };
const garder = (k, v) => { try { localStorage.setItem(k, v) } catch {} };
const pluriel = (n, un, des) => `${n} ${n > 1 ? des : un}`;

const moi = GENS.find(g => g.moi), bloques = new Set();
let ici = "cafe", reponseA = null, acces = "connexion", rubrique = "apercu", conservation = "7 jours", capacite = 30, ecran = "";
const connus = new Map(GENS.map(g => [g.p, g]));
const qui = p => connus.get(p) || { p, m: (MEMBRES.find(x => x.p === p) || {}).m || "inf", s: "absent" };
const salon = id => SALONS.find(s => s.id === id);
const actifs = () => SALONS.filter(s => s.actif);
const dans = id => GENS.filter(g => g.salon === id && !bloques.has(g.p));
const base = Date.now();
for (const l of Object.values(MESSAGES)) for (const m of l) m.h = new Date(base - m.t * 60000);
const heure = d => d.toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });

const initiales = p => { const m = p.split(/[\s’']+/).filter(w => w.length > 2); return ((m[0] || p)[0] + (m[1] ? m[1][0] : "")).toUpperCase() };
const avatar = (g, tag = "span", attr = "") => `<${tag} class="av ${g.m} ${g.s}" ${attr}>${esc(initiales(g.p))}<span class="pt"></span></${tag}>`;
/* Plus il y a de monde, plus la porte est levée */
const volet = n => n ? Math.max(14, 62 - n * 7) : 100;

/* Thème */
const sombre = () => { const t = document.documentElement.dataset.theme; return t ? t === "dark" : matchMedia("(prefers-color-scheme:dark)").matches };
const boutonTheme = () => {
  const s = sombre(), b = $("#theme");
  b.setAttribute("aria-label", s ? "Passer en mode clair" : "Passer en mode sombre"); b.title = b.getAttribute("aria-label");
  b.innerHTML = s ? '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M18.4 5.6 17 7M7 17l-1.4 1.4"/></svg>' : '<svg viewBox="0 0 24 24"><path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z"/></svg>';
};
if (lire("caserne-theme")) document.documentElement.dataset.theme = lire("caserne-theme");
$("#theme").onclick = () => { const t = sombre() ? "light" : "dark"; document.documentElement.dataset.theme = t; garder("caserne-theme", t); boutonTheme() };
const guetTheme = new MutationObserver(boutonTheme);
guetTheme.observe(document.documentElement, { attributes: true, attributeFilter: ["data-theme"] });

let minuteur;
const dire = t => { const e = $("#toast"); e.textContent = t; e.classList.add("on"); clearTimeout(minuteur); minuteur = setTimeout(() => e.classList.remove("on"), 2800) };
const dlg = $("#dlg");
const ouvrir = html => { dlg.innerHTML = html; if (!dlg.open) dlg.showModal() };
dlg.addEventListener("click", e => { if (e.target === dlg || e.target.closest("[data-fermer]")) dlg.close() });

/* ---------- Accueil ---------- */
const dessinerFacade = () => {
  const l = actifs(), n = GENS.filter(g => l.some(s => s.id === g.salon)).length;
  $("#nb-total").textContent = pluriel(n, "personne est là en ce moment", "personnes sont là en ce moment");
  $("#portes").innerHTML = l.map(s => { const g = dans(s.id);
    return `<button type="button" class="porte" data-salon="${s.id}" aria-label="${esc(s.nom)}, ${pluriel(g.length, "présent", "présents")}"><span class="baie"><span class="gens-porte">${g.slice(0, 5).map(x => `<span class="gus ${x.m}"></span>`).join("")}</span><span class="volet" style="height:${volet(g.length)}%"></span><span class="compte">${g.length}</span></span><span class="nom"><span class="long">${esc(s.nom)}</span><span class="court">${esc(s.court || s.nom)}</span></span></button>` }).join("");
};
$("#portes").onclick = e => { const b = e.target.closest("[data-salon]"); if (b) { entrer(b.dataset.salon); location.hash = "salons" } };

const VUES = {
  connexion: () => `<form data-f="connexion"><h2>Bon retour parmi nous</h2>
    <label>Adresse e-mail<input id="c-mail" value="noctambule@exemple.fr" readonly></label>
    <label>Mot de passe<input id="c-passe" type="password" value="maquette" readonly autocomplete="off"></label>
    <button class="btn">Entrer dans La Caserne</button>
    <button type="button" class="lien" data-acces="oubli">Mot de passe oublié</button>
    <p class="aide">Maquette : les champs sont préremplis, aucun identifiant réel n’est demandé.</p></form>`,
  oubli: () => `<form data-f="oubli"><h2>Nouveau mot de passe</h2><p>Nous vous enverrons un lien pour en choisir un autre.</p>
    <label>Adresse e-mail<input value="noctambule@exemple.fr" readonly></label>
    <button class="btn">Envoyer le lien</button><button type="button" class="lien" data-acces="connexion">Revenir à la connexion</button></form>`,
  invitation: () => `<form data-f="invitation"><h2>Rejoindre la bêta</h2>
    <label>Code d’invitation<input value="CAS-9WLD-H6" readonly></label>
    <label>Pseudonyme<input id="i-pseudo" maxlength="24" value="Noctambule" required autocomplete="off"><small>Seul nom visible. Évitez votre vrai nom.</small></label>
    <div class="deux"><label>Profession<select id="i-metier">${Object.entries(METIERS).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></label>
    <label>Département<select id="i-dep"><option value="">Facultatif</option><option>Hérault</option><option>Moselle</option><option>Nord</option><option>Vosges</option></select></label></div>
    <label class="coche"><input type="checkbox" id="i-voir">Afficher mon département. Masqué par défaut, et toujours caché quand je suis « De garde ».</label>
    <label class="coche"><input type="checkbox" required>J’accepte la charte : aucune donnée de patient, aucune information opérationnelle, du respect.</label>
    <button class="btn">Créer mon compte</button>
    <p class="aide">La profession est déclarative, elle n’est pas vérifiée.</p></form>`,
  verif: () => `<form data-f="connexion"><h2>Vérifiez votre boîte mail</h2><p>Un lien de confirmation vient de partir. Votre adresse ne sera jamais visible des autres membres.</p><button class="btn">Simuler le clic sur le lien</button></form>`,
};
const dessinerAcces = () => {
  $("#acces").innerHTML = VUES[acces]();
  $$(".onglets button").forEach(b => b.setAttribute("aria-selected", b.dataset.acces === (acces === "invitation" || acces === "verif" ? "invitation" : "connexion")));
};
$(".acces").onclick = e => { const b = e.target.closest("[data-acces]"); if (b) { acces = b.dataset.acces; dessinerAcces() } };
$("#acces").onsubmit = e => {
  e.preventDefault(); const f = e.target.dataset.f;
  if (f === "connexion") { acces = "connexion"; location.hash = "salons" }
  if (f === "oubli") { acces = "connexion"; dessinerAcces(); dire("Lien envoyé (simulation)") }
  if (f === "invitation") {
    const p = $("#i-pseudo").value.trim();
    if (!p) return;
    if (GENS.some(g => !g.moi && g.p.toLowerCase() === p.toLowerCase())) return dire("Ce pseudonyme est déjà pris, essayez-en un autre.");
    connus.delete(moi.p); for (const l of Object.values(MESSAGES)) for (const m of l) if (m.p === moi.p) m.p = p;
    MEMBRES[0].p = p; moi.p = p; moi.m = MEMBRES[0].m = $("#i-metier").value; moi.dep = $("#i-voir").checked ? $("#i-dep").value : ""; connus.set(p, moi);
    acces = "verif"; dessinerAcces();
  }
};

/* ---------- Salons ---------- */
const dessinerSalons = () => {
  $("#liste-salons").innerHTML = actifs().map(s => { const g = dans(s.id), n = g.length;
    return `<button type="button" class="salon${s.nonlus ? " nonlu" : ""}" data-salon="${s.id}" ${s.id === ici ? 'aria-current="true"' : ""}>
    <span class="mini" aria-hidden="true"><span class="gens-porte">${g.slice(0, 3).map(x => `<span class="gus ${x.m}"></span>`).join("")}</span><span class="volet" style="height:${n ? Math.max(8, 38 - n * 4) : 100}%"></span></span>
    <span><span class="n">${esc(s.nom)}</span><br><span class="doux">${n ? `<b>${n}</b> ${n > 1 ? "présents" : "présent"}` : "Personne pour l’instant"}</span></span>
    ${s.nonlus ? `<span class="pastille" aria-label="${s.nonlus} non lus">${s.nonlus}</span>` : ""}</button>` }).join("");
  $("#moi").innerHTML = `<div class="qui">${avatar(moi)}<span>${esc(moi.p)}<br><span class="doux">${METIERS[moi.m]}</span></span></div>
    <div class="statuts" role="group" aria-label="Mon statut">${Object.entries(STATUTS).map(([k, v]) => `<button type="button" class="${k}" data-statut="${k}" aria-pressed="${k === moi.s}"><span class="pt"></span>${v}</button>`).join("")}</div>
    ${moi.s === "garde" ? '<p class="doux">Seul « De garde » est affiché. Ni lieu, ni horaire, ni équipe.</p>' : ""}`;
};
const metier = g => METIERS[g.m] + (g.dep && g.s !== "garde" ? `, ${esc(g.dep)}` : "");
const dessinerGens = () => {
  const l = dans(ici), autres = GENS.filter(g => g.salon !== ici && !bloques.has(g.p) && salon(g.salon)?.actif);
  $("#gens").innerHTML = `<h3>${l.length ? `${l.length} dans ce salon` : "Personne dans ce salon"}</h3>` + l.map(g => `<button type="button" class="pers ${g.m} ${g.s}" data-fiche="${esc(g.p)}">${avatar(g)}<span><b>${esc(g.p)}${g.moi ? " (vous)" : ""}</b><span class="metier">${metier(g)}</span>${g.s === "dispo" ? "" : `<span class="doux">, ${STATUTS[g.s].toLowerCase()}</span>`}</span></button>`).join("") +
    `<h3>${autres.length} ailleurs dans La Caserne</h3>` + autres.map(g => `<button type="button" class="pers loin ${g.m}" data-fiche="${esc(g.p)}">${avatar(g)}<span><b>${esc(g.p)}</b><span class="doux">${esc(salon(g.salon).nom)}</span></span></button>`).join("");
  $("#nb-ici").textContent = l.length;
};
const dessinerTete = () => {
  const s = salon(ici), l = dans(ici);
  $("#tete").innerHTML = `<div><h2>${esc(s.nom)}</h2><p class="doux">${esc(s.sujet)}</p></div><div class="foule" aria-hidden="true">${l.slice(0, 6).map(g => avatar(g)).join("")}</div>`;
  $("#texte").placeholder = innerWidth < 600 ? "Votre message" : `Écrire dans « ${s.nom} »`;
};
const seulsSmileys = x => /^(\p{Extended_Pictographic}|\uFE0F|\s){1,8}$/u.test(x);
const htmlMsg = (m, i, l) => {
  if (m.e) return bloques.has(m.e) ? "" : `<p class="entree"><b>${esc(m.e)}</b> ${m.sort ? "quitte le salon" : "entre dans le salon"}</p>`;
  if (bloques.has(m.p) || m.suppr) return "";
  const g = qui(m.p), av = l[i - 1], suite = av && av.p === m.p && !av.suppr && !m.r && m.r !== 0 && m.h - av.h < 300000, c = m.r != null ? l[m.r] : null;
  return `<div class="msg ${g.m}${suite ? " suite" : ""}${g.moi ? " perso" : ""}" data-i="${i}">
    ${avatar(g, "button", `type="button" data-fiche="${esc(m.p)}" aria-label="Profil de ${esc(m.p)}"`)}
    <div class="ent"><button type="button" class="pseudo" data-fiche="${esc(m.p)}">${esc(m.p)}</button><span class="doux">${METIERS[g.m]}</span><time>${heure(m.h)}</time></div>
    <div class="corps">${c && !bloques.has(c.p) ? `<button type="button" class="citation" data-vers="${m.r}"><b>${esc(c.p)}</b> ${esc(c.x)}</button>` : ""}<span class="txt${seulsSmileys(m.x) ? " gros" : ""}">${esc(m.x).replace(/\n/g, "<br>")}</span></div>
    <div class="actions"><button type="button" data-rep="${i}">Répondre</button>${g.moi ? `<button type="button" data-suppr="${i}">Supprimer</button>` : `<button type="button" data-sig="${i}">Signaler</button>`}</div></div>`;
};
const fil = $("#fil");
const enBas = () => fil.scrollHeight - fil.scrollTop - fil.clientHeight < 90;
const descendre = () => { fil.scrollTop = fil.scrollHeight; $("#nouveaux").hidden = true };
const dessinerFil = (bas = true) => {
  const l = MESSAGES[ici] || [], s = salon(ici), y = fil.scrollTop;
  fil.innerHTML = (s.rappel ? `<p class="rappel">${esc(s.rappel)}</p>` : "") + (l.length ? `<p class="garde-hist">Les messages s’effacent après ${conservation}.</p>` + l.map(htmlMsg).join("") :
    `<div class="vide-salon"><h2>La porte est ouverte</h2><p>Personne n’a encore parlé ici. Lancez la conversation, ou passez au café voir qui est là.</p><button type="button" class="btn2" data-salon="cafe">Aller au café du SSSM</button></div>`);
  if (bas) descendre(); else fil.scrollTop = y;
};
const ajouter = (id, m) => {
  const l = MESSAGES[id]; m.h = new Date(); l.push(m);
  if (id !== ici || ecran !== "salons") { if (id !== ici && m.p !== moi.p) { salon(id).nonlus++; dessinerSalons() } return dessinerFil() }
  const bas = enBas() || m.p === moi.p;
  if (l.length === 1) return dessinerFil();
  fil.insertAdjacentHTML("beforeend", htmlMsg(m, l.length - 1, l));
  if (bas) descendre(); else $("#nouveaux").hidden = false;
};
$("#nouveaux").onclick = descendre;
fil.addEventListener("scroll", () => { if (enBas()) $("#nouveaux").hidden = true });

const vue = v => { $("#e-salons").dataset.vue = v; $$(".barre button").forEach(b => b.toggleAttribute("aria-current", b.dataset.vue === v)); if (v === "chat") descendre() };
$(".barre").onclick = e => { const b = e.target.closest("[data-vue]"); if (b) vue(b.dataset.vue) };
const tout = () => { dessinerSalons(); dessinerTete(); dessinerGens(); dessinerFil(); dessinerFacade() };
const entrer = id => { ici = id; moi.salon = id; salon(id).nonlus = 0; annulerReponse(); $("#saisie-info").textContent = ""; tout(); vue("chat"); planifier(3500) };

const annulerReponse = () => { reponseA = null; $("#cite").hidden = true };
const texte = $("#texte"), ajuster = () => { texte.style.height = "auto"; texte.style.height = texte.scrollHeight + "px" };
const envoyer = () => {
  const x = texte.value.trim(); if (!x) return;
  ajouter(ici, { p: moi.p, x, r: reponseA }); texte.value = ""; ajuster(); annulerReponse(); $("#smileys").hidden = true;
  const autre = dans(ici).filter(g => !g.moi); if (autre.length) { const g = autre[Math.floor(Math.random() * autre.length)], r = MESSAGES[ici].length - 1; parler(ici, { p: g.p, x: REPONSES[Math.floor(Math.random() * REPONSES.length)], r }, 1200) }
};
$("#composer").onsubmit = e => { e.preventDefault(); envoyer(); texte.focus() };
texte.oninput = ajuster;
texte.onkeydown = e => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); envoyer() } if (e.key === "Escape") annulerReponse() };
$("#smileys").innerHTML = SMILEYS.map(s => `<button type="button" aria-label="${s}">${s}</button>`).join("");
$("#b-smiley").onclick = () => { const p = $("#smileys"); p.hidden = !p.hidden; $("#b-smiley").setAttribute("aria-expanded", !p.hidden) };
$("#smileys").onclick = e => { const b = e.target.closest("button"); if (b) { texte.setRangeText(b.textContent, texte.selectionStart, texte.selectionEnd, "end"); texte.focus(); ajuster() } };

/* Vie du salon, simulée */
let prochain, parole;
const parler = (id, m, delai = 0) => {
  clearTimeout(parole); clearTimeout(prochain);
  parole = setTimeout(() => {
    if (id !== ici) return;
    $("#saisie-info").innerHTML = `<i><span></span></i>${esc(m.p)} écrit…`;
    parole = setTimeout(() => { if (id !== ici) return; $("#saisie-info").textContent = ""; if (!bloques.has(m.p)) ajouter(id, m); planifier(6000) }, 1900);
  }, delai);
};
const planifier = d => { clearTimeout(prochain); prochain = setTimeout(() => { const m = ecran === "salons" && DIRECT[ici]?.shift(); if (m) parler(ici, m) }, d) };

/* Fiche, blocage, signalement */
const fiche = p => { const g = qui(p);
  ouvrir(`<div class="fiche ${g.m}">${avatar(g)}<div><h2>${esc(g.p)}</h2><p>${metier(g)}</p></div></div><p class="doux">${STATUTS[g.s]}. Profession déclarée, non vérifiée.</p>
  <div class="btns">${g.moi ? "" : `<button class="btn2" type="button" data-bloquer="${esc(p)}">Bloquer</button>`}<button class="btn2" type="button" data-fermer>Fermer</button></div>`) };
const signaler = i => { const m = MESSAGES[ici][i];
  ouvrir(`<form id="f-sig"><h2>Signaler ce message</h2><p class="extrait">${esc(m.x)}</p>${["Patient identifiable", "Information opérationnelle", "Propos déplacés", "Publicité ou spam"].map((t, k) => `<label class="coche"><input type="radio" name="motif" value="${t}" ${k ? "" : "checked"}>${t}</label>`).join("")}<div class="btns"><button class="btn">Envoyer aux modérateurs</button><button class="btn2" type="button" data-fermer>Annuler</button></div></form>`);
  $("#f-sig").onsubmit = e => { e.preventDefault(); SIGNALEMENTS.unshift({ id: Date.now(), p: m.p, salon: salon(ici).nom, x: m.x, motif: new FormData(e.target).get("motif"), par: moi.p, t: "à l’instant", m }); dlg.close(); dessinerAdmin(); dire("Signalement envoyé aux modérateurs") } };
document.addEventListener("click", e => {
  const b = e.target.closest("[data-fiche],[data-bloquer],[data-sig],[data-rep],[data-suppr],[data-vers],[data-statut],#liste-salons [data-salon],#fil [data-salon],[data-annule]");
  if (!b) { const m = e.target.closest(".msg"); if (m) { const o = m.classList.contains("ouvert"); $$(".msg.ouvert").forEach(x => x.classList.remove("ouvert")); m.classList.toggle("ouvert", !o) } return }
  const d = b.dataset;
  if (d.fiche) fiche(d.fiche);
  else if (d.bloquer) { bloques.add(d.bloquer); dlg.close(); tout(); dire(`${d.bloquer} est bloqué : vous ne verrez plus ses messages`) }
  else if (d.sig) signaler(+d.sig);
  else if (d.rep) { reponseA = +d.rep; const m = MESSAGES[ici][reponseA]; $("#cite").innerHTML = `<span>Réponse à <b>${esc(m.p)}</b> : ${esc(m.x)}</span><button type="button" class="lien" data-annule="1">Annuler</button>`; $("#cite").hidden = false; texte.focus() }
  else if (d.annule) annulerReponse();
  else if (d.suppr) { MESSAGES[ici][+d.suppr].suppr = true; dessinerFil(false); dire("Message supprimé") }
  else if (d.vers) { const c = fil.querySelector(`[data-i="${d.vers}"]`); c?.scrollIntoView({ block: "center" }) }
  else if (d.statut) { moi.s = d.statut; dessinerSalons(); dessinerGens(); dessinerFil(false) }
  else if (d.salon) entrer(d.salon);
});

/* ---------- Administration ---------- */
const RUBRIQUES = { apercu: "Vue d’ensemble", signalements: "Signalements", membres: "Membres", invitations: "Invitations", salons: "Salons", reglages: "Réglages" };
const noter = x => JOURNAL.unshift({ t: heure(new Date()), x: `${moi.p} ${x}` });
const htmlSig = s => `<div class="rang"><div class="g"><b>${esc(s.p)}</b> <span class="doux">dans ${esc(s.salon)}, ${esc(s.t)}</span><p class="extrait">${esc(s.x)}</p><span class="etat mal">${esc(s.motif)}</span> <span class="doux">signalé par ${esc(s.par)}</span></div>
  <div class="btns"><button class="btn" type="button" data-a="retirer" data-id="${s.id}">Supprimer le message</button><button class="btn2" type="button" data-a="suspendre" data-p="${esc(s.p)}">Suspendre</button><button class="btn2" type="button" data-a="classer" data-id="${s.id}">Classer sans suite</button></div></div>`;
const PAGES = {
  apercu: () => { const max = Math.max(...HEURES), n = GENS.length;
    return `<h2>Vue d’ensemble</h2><p class="doux">Bêta fermée, chiffres fictifs.</p>
    <div class="chiffres"><div><b>${n}</b>connectés maintenant</div><div><b>27</b>membres sur ${capacite}</div><div><b>312</b>messages en 24 h</div><div><b>${SIGNALEMENTS.length}</b>signalements à traiter</div></div>
    <h3>La Caserne vit surtout en soirée</h3><p class="doux">Personnes connectées par heure, hier</p>
    <div class="barres" role="img" aria-label="Fréquentation par heure, maximum ${max} personnes à 21 h">${HEURES.map((v, h) => `<div class="${v === max ? "pic" : ""}" title="${h} h : ${v}">${v === max ? `<em>${v}</em>` : ""}<i style="height:${v / max * 78}%"></i><span>${h % 6 ? "" : h + " h"}</span></div>`).join("")}</div>
    ${SIGNALEMENTS.length ? `<h3>À traiter en premier</h3>${htmlSig(SIGNALEMENTS[0])}` : ""}
    <h3>Journal de modération</h3>${JOURNAL.map(j => `<div class="rang"><span class="doux" style="width:52px">${esc(j.t)}</span><span class="g">${esc(j.x)}</span></div>`).join("")}` },
  signalements: () => `<h2>Signalements</h2><p class="doux">Un message signalé est mis de côté jusqu’à la décision, même après ${conservation}.</p>${SIGNALEMENTS.map(htmlSig).join("") || '<h3>Tout est traité</h3><p>Aucun signalement en attente.</p>'}`,
  membres: () => `<h2>Membres</h2><p class="doux">Extrait de la liste. Les adresses e-mail n’apparaissent pas ici.</p>${MEMBRES.map((m, i) => `<div class="rang ${m.m}">${avatar({ ...m, s: m.vu === "En ligne" ? "dispo" : "absent" })}<div class="g"><b>${esc(m.p)}</b><br><span class="doux">${METIERS[m.m]}, ${esc(m.vu.toLowerCase())}</span></div><span class="etat ${m.etat === "Actif" ? "bien" : "mal"}">${m.etat}</span>
    ${i ? `<select aria-label="Rôle de ${esc(m.p)}" data-role="${i}" style="width:150px">${["Membre", "Modérateur", "Administrateur"].map(r => `<option ${r === m.role ? "selected" : ""}>${r}</option>`).join("")}</select>
    <div class="btns">${m.etat === "Actif" ? `<button class="btn2" type="button" data-a="suspendre" data-p="${esc(m.p)}">Suspendre</button>` : `<button class="btn2" type="button" data-a="retablir" data-p="${esc(m.p)}">Rétablir</button>`}${m.etat === "Banni" ? "" : `<button class="btn2" type="button" data-a="bannir" data-p="${esc(m.p)}">Bannir</button>`}</div>` : '<span class="doux">Vous, administrateur</span>'}</div>`).join("")}`,
  invitations: () => `<h2>Invitations</h2><p class="doux">Un code sert une seule fois et expire après 14 jours. Contrôle prévu côté serveur.</p>
    <div class="chiffres"><div><b>27</b>places prises</div><div><b>${Math.max(0, capacite - 27)}</b>places restantes</div></div><p style="margin:20px 0"><button class="btn" type="button" data-a="inviter">Créer une invitation</button></p>
    ${INVITATIONS.map((v, i) => `<div class="rang"><div class="g"><code>${v.code}</code><br><span class="doux">${v.pour}, créée le ${v.date}</span></div><span class="etat ${v.etat === "Utilisée" ? "bien" : v.etat === "En attente" ? "" : "mal"}">${v.etat}</span>${v.etat === "En attente" ? `<button class="btn2" type="button" data-a="revoquer" data-id="${i}">Révoquer</button>` : ""}</div>`).join("")}`,
  salons: () => `<h2>Salons</h2><p class="doux">Un salon fermé disparaît de l’accueil et de la liste. Son historique suit la durée de conservation.</p>${SALONS.map(s => `<div class="rang"><button type="button" class="inter" role="switch" aria-checked="${s.actif}" aria-label="${esc(s.nom)}" data-a="basculer" data-id="${s.id}" ${s.id === "cafe" ? "disabled" : ""}></button><div class="g"><b>${esc(s.nom)}</b><br><span class="doux">${s.id === "cafe" ? "Salon d’arrivée, toujours ouvert" : s.actif ? "Ouvert" : "Fermé"}</span></div><span class="doux">${pluriel(dans(s.id).length, "présent", "présents")}</span></div>`).join("")}`,
  reglages: () => `<h2>Réglages</h2><p class="doux">Les changements s’appliquent tout de suite dans la maquette.</p>
    <div class="reglage"><label for="r-cons">Conservation des messages<br><small>Au-delà, ils sont effacés définitivement.</small></label><select id="r-cons">${["24 heures", "72 heures", "7 jours", "14 jours", "30 jours"].map(v => `<option ${v === conservation ? "selected" : ""}>${v}</option>`).join("")}</select></div>
    <div class="reglage"><label for="r-cap">Nombre maximal de membres<br><small>La bêta vise 15 à 30 personnes.</small></label><select id="r-cap">${[30, 50, 100].map(v => `<option ${v === capacite ? "selected" : ""}>${v}</option>`).join("")}</select></div>
    <div class="reglage"><label for="r-freq">Limite d’envoi<br><small>Freine le spam sans gêner une vraie conversation.</small></label><select id="r-freq"><option>10 messages par minute</option><option>20 messages par minute</option></select></div>`,
};
const dessinerAdmin = () => {
  $("#menu-admin").innerHTML = Object.entries(RUBRIQUES).map(([k, v]) => `<button type="button" data-r="${k}" ${k === rubrique ? 'aria-current="page"' : ""}>${v}${k === "signalements" && SIGNALEMENTS.length ? `<span class="pastille">${SIGNALEMENTS.length}</span>` : ""}</button>`).join("");
  $("#page-admin").innerHTML = PAGES[rubrique]();
};
$("#menu-admin").onclick = e => { const b = e.target.closest("[data-r]"); if (b) { rubrique = b.dataset.r; dessinerAdmin(); $("#page-admin").scrollTop = 0; $("#menu-admin [aria-current]").scrollIntoView({ block: "nearest", inline: "center" }) } };
const etat = (p, v) => { const m = MEMBRES.find(x => x.p === p); if (m) m.etat = v; else MEMBRES.push({ p, m: qui(p).m, role: "Membre", etat: v, vu: "En ligne" }) };
const sortir = p => { const i = GENS.findIndex(g => g.p === p && !g.moi); if (i >= 0) GENS.splice(i, 1) };
$("#page-admin").onclick = e => {
  const b = e.target.closest("[data-a]"); if (!b) return; const { a, id, p } = b.dataset;
  const otee = () => SIGNALEMENTS.splice(SIGNALEMENTS.findIndex(s => s.id === +id), 1)[0];
  if (a === "retirer") { const s = otee(); if (s.m) s.m.suppr = true; noter(`a supprimé un message (${s.motif.toLowerCase()})`); dire("Message supprimé") }
  if (a === "classer") { otee(); noter("a classé un signalement sans suite"); dire("Signalement classé") }
  if (a === "suspendre") { etat(p, "Suspendu"); sortir(p); noter(`a suspendu ${p}`); dire(`${p} est suspendu`) }
  if (a === "retablir") { etat(p, "Actif"); noter(`a rétabli ${p}`); dire(`${p} est rétabli`) }
  if (a === "bannir") return ouvrir(`<h2>Bannir ${esc(p)} ?</h2><p>Ses sessions seront fermées, et son invitation ne pourra plus servir.</p><div class="btns"><button class="btn" type="button" id="b-ban">Bannir</button><button class="btn2" type="button" data-fermer>Annuler</button></div>`), $("#b-ban").onclick = () => { etat(p, "Banni"); sortir(p); noter(`a banni ${p}`); dlg.close(); dessinerAdmin(); tout(); dire(`${p} est banni`) };
  if (a === "inviter") { const c = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789", h = n => Array.from({ length: n }, () => c[Math.floor(Math.random() * c.length)]).join(""); INVITATIONS.unshift({ code: `CAS-${h(4)}-${h(2)}`, pour: "Sans groupe", etat: "En attente", date: new Date().toLocaleDateString("fr-FR", { day: "numeric", month: "short" }) }); noter("a créé une invitation"); dire("Invitation créée") }
  if (a === "revoquer") { INVITATIONS[+id].etat = "Révoquée"; noter("a révoqué une invitation"); dire("Invitation révoquée") }
  if (a === "basculer") { const s = salon(id); s.actif = !s.actif; if (!s.actif) { GENS.filter(g => g.salon === id).forEach(g => g.salon = "cafe"); if (ici === id) ici = "cafe" } noter(`a ${s.actif ? "ouvert" : "fermé"} le salon « ${s.nom} »`); dire(`${s.nom} : ${s.actif ? "ouvert" : "fermé, les présents rejoignent le café"}`) }
  dessinerAdmin(); tout();
};
$("#page-admin").onchange = e => {
  const t = e.target;
  if (t.dataset.role) { const m = MEMBRES[+t.dataset.role]; m.role = t.value; noter(`a donné à ${m.p} le rôle ${t.value.toLowerCase()}`); dire(`${m.p} : ${t.value.toLowerCase()}`) }
  if (t.id === "r-cons") { conservation = t.value; dessinerFil(); dire(`Conservation : ${conservation}`) }
  if (t.id === "r-cap") { capacite = +t.value; dire(`Maximum : ${capacite} membres`) }
};

/* ---------- Navigation entre les trois écrans ---------- */
const router = () => {
  const h = location.hash.slice(1); ecran = ["accueil", "salons", "admin"].includes(h) ? h : "accueil";
  $$(".ecran").forEach(x => x.hidden = x.id !== "e-" + ecran);
  $$(".demo nav a").forEach(a => a.toggleAttribute("aria-current", a.hash === "#" + ecran));
  if (ecran === "accueil") dessinerFacade();
  if (ecran === "salons") { tout(); vue("chat"); planifier(3500) }
  if (ecran === "admin") dessinerAdmin();
};
addEventListener("hashchange", router);
boutonTheme(); dessinerAcces(); router();
}
