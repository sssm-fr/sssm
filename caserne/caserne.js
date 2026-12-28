/* La Caserne, maquette cliquable. Aucun appel réseau, aucune base de données. */
{
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const esc = s => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const lire = k => { try { return localStorage.getItem(k) } catch { return null } };
const garder = (k, v) => { try { localStorage.setItem(k, v) } catch {} };
const pluriel = (n, un, des) => `${n} ${n > 1 ? des : un}`;

/* Personnes incarnées dans la démonstration. En production, statut et rôle viennent du serveur. */
const PERSONAS = { verifie: { p: "Hirondelle", m: "inf", s: "dispo" }, moderateur: { p: "Écoutille", m: "pha", s: "dispo" }, admin: GENS.find(g => g.moi) };
let moi = PERSONAS.admin;
const candidat = PERSONAS.verifie, bloques = new Set();
let ici = "cafe", reponseA = null, acces = "connexion", rubrique = "apercu", conservation = "7 jours", capacite = 30, ecran = "", session = "visiteur", etape = 1, codeEnvoye = false, carteJointe = false, demande = { methode: "mail" };
const connus = new Map([...GENS, ...Object.values(PERSONAS)].map(g => [g.p, g]));
const membre = () => ["verifie", "moderateur", "admin"].includes(session);
const gestion = () => ["moderateur", "admin"].includes(session);
const patron = () => session === "admin";
const qui = p => connus.get(p) || { p, m: (MEMBRES.find(x => x.p === p) || {}).m || "inf", s: "absent" };
const salon = id => SALONS.find(s => s.id === id);
const actifs = () => SALONS.filter(s => s.actif);
const dedans = () => GENS.filter(g => !g.moi || membre());
const dans = id => dedans().filter(g => g.salon === id && !bloques.has(g.p));
const badge = '<svg class="vf" role="img" aria-label="Membre vérifié"><title>Membre vérifié</title><use href="#vf"/></svg>';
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
const dire = t => { const e = $("#toast"); e.textContent = t; e.classList.add("on"); clearTimeout(minuteur); minuteur = setTimeout(() => e.classList.remove("on"), 2200) };
const dlg = $("#dlg");
const ouvrir = html => { dlg.innerHTML = html; if (!dlg.open) dlg.showModal() };
dlg.addEventListener("click", e => { if (e.target === dlg || e.target.closest("[data-fermer]")) dlg.close() });

/* ---------- Accueil ---------- */
const dessinerFacade = (ouvrirPortes = false) => {
  const l = actifs(), v = membre(), n = dedans().filter(g => l.some(s => s.id === g.salon)).length;
  /* Avant connexion : le total seul, et toutes les portes identiques */
  $("#nb-total").textContent = v || n >= 5 ? pluriel(n, "personne est là en ce moment", "personnes sont là en ce moment") : "La Caserne est ouverte";
  $("#portes").classList.toggle("cinq", l.length === 5);
  $("#portes").innerHTML = l.map(s => { const g = dans(s.id), h = volet(g.length);
    return `<button type="button" class="porte" data-salon="${s.id}" ${v ? "" : "disabled"} aria-label="${esc(s.nom)}${v ? ", " + pluriel(g.length, "présent", "présents") : ", réservé aux membres"}"><span class="baie">${v ? `<span class="gens-porte">${g.slice(0, l.length === 5 && s === l[0] ? 9 : 5).map(x => `<span class="gus ${x.m}"></span>`).join("")}</span>` : ""}<span class="volet${v && !g.length ? " eteint" : ""}" data-h="${h}" style="height:${v && !ouvrirPortes ? h : 88}%"></span>${v ? `<span class="compte">${g.length}</span>` : ""}</span><span class="nom"><span class="long">${esc(s.nom)}</span><span class="court">${esc(s.court || s.nom)}</span></span></button>` }).join("");
  if (ouvrirPortes) { $("#portes").getBoundingClientRect(); $$("#portes .volet").forEach(e => e.style.height = e.dataset.h + "%") }
};
$("#portes").onclick = e => { const b = e.target.closest("[data-salon]"); if (b) { entrer(b.dataset.salon); location.hash = "salons" } };

const VUES = {
  connexion: () => membre() ? `<form data-f="connexion"><h2>Bonjour ${esc(moi.p)}</h2><p>Vous êtes connecté.</p><button class="btn">Entrer dans La Caserne</button><button type="button" class="lien" data-sortir="1">Se déconnecter</button></form>` : `<form data-f="connexion"><h2>Bon retour parmi nous</h2>
    <label>Adresse e-mail<input id="c-mail" value="${esc("hirondelle@exemple.fr")}" readonly></label>
    <label>Mot de passe<input id="c-passe" type="password" value="maquette" readonly autocomplete="off"></label>
    <button class="btn">Entrer dans La Caserne</button>
    <button type="button" class="lien" data-acces="oubli">Mot de passe oublié</button>
    <p class="aide">Maquette : les champs sont préremplis, aucun identifiant réel n’est demandé.</p></form>`,
  oubli: () => `<form data-f="oubli"><h2>Nouveau mot de passe</h2><p>Nous vous enverrons un lien pour en choisir un autre.</p>
    <label>Adresse e-mail<input value="hirondelle@exemple.fr" readonly></label>
    <button class="btn">Envoyer le lien</button><button type="button" class="lien" data-acces="connexion">Revenir à la connexion</button></form>`,
  invitation: () => ETAPES[etape](),
};
const tete = t => `<p class="aide">Étape ${etape} sur 3</p><h2>${t}</h2>`;
const retour = '<button type="button" class="lien" data-retour="1">Revenir à l’étape précédente</button>';
const ETAPES = {
  1: () => `<form data-f="compte">${tete("Demander à rejoindre La Caserne")}
    <label>Code d’invitation à la bêta<input value="CAS-9WLD-H6" readonly></label>
    <label>Pseudonyme<input id="i-pseudo" maxlength="24" value="${esc(candidat.p)}" required autocomplete="off"><small>Seul nom visible. Évitez votre vrai nom.</small></label>
    <div class="deux"><label>Profession<select id="i-metier">${Object.entries(METIERS).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></label>
    <label>Département<select id="i-dep"><option value="">Facultatif</option><option>Hérault</option><option>Moselle</option><option>Nord</option><option>Vosges</option></select></label></div>
    <label class="coche"><input type="checkbox" id="i-voir">Afficher mon département. Masqué par défaut, et toujours caché quand je suis « De garde ».</label>
    <label class="coche"><input type="checkbox" required>J’accepte la charte : aucune donnée de patient, aucune information opérationnelle, du respect.</label>
    <button class="btn">Continuer</button></form>`,
  2: () => `<form data-f="methode">${tete("Choisir un mode de vérification")}
    <p>L’inscription seule n’ouvre pas les salons. Montrez-nous que vous êtes du métier, un modérateur validera.</p>
    ${[["mail", "Mon e-mail de SDIS, BSPP ou BMPM", "Le plus rapide. Adresse individuelle uniquement."], ["carte", "Ma carte professionnelle", "Si vous n’avez pas d’e-mail institutionnel. Photo effacée dès la décision."], ["parrain", "Un collègue me parraine", "Un membre vérifié vous remet un code."]].map(([k, a, b]) => `<label class="choix"><input type="radio" name="methode" value="${k}" ${demande.methode === k ? "checked" : ""}><span>${a}<small>${b}</small></span></label>`).join("")}
    <button class="btn">Continuer</button>${retour}</form>`,
  3: () => ({
    mail: () => `<form data-f="mail">${tete("Votre e-mail institutionnel")}
      <label>Adresse institutionnelle<input value="prenom.nom@sdis-a.example" readonly><small>Elle sert une seule fois. Nous ne gardons que le domaine et une empreinte, pour éviter les doublons.</small></label>
      ${codeEnvoye ? '<label>Code reçu par e-mail<input value="482 913" readonly><small>Valable 15 minutes.</small></label><button class="btn">Envoyer ma demande</button>' : '<button class="btn">Recevoir un code</button>'}${retour}
      <p class="aide">Les boîtes partagées (contact@, secretariat@) ne sont pas acceptées.</p></form>`,
    carte: () => `<form data-f="carte">${tete("Votre carte professionnelle")}
      <p>Laissez visibles votre photo, votre nom, votre profession et votre service. <b>Cachez le reste, matricule compris.</b></p>
      ${carteJointe ? carte() : '<button type="button" class="depot" data-joindre="1">Joindre une carte d’exemple<small>Simulation, aucun fichier réel n’est demandé</small></button>'}
      <p class="aide">Seuls les modérateurs habilités la voient. Elle est effacée dès la décision, et au plus tard après 7 jours.</p>
      <button class="btn" ${carteJointe ? "" : "disabled"}>Envoyer ma demande</button>${retour}</form>`,
    parrain: () => `<form data-f="parrain">${tete("Votre code de parrainage")}
      <label>Code remis par votre collègue<input value="PAR-6HXM-T4" readonly><small>Il sert une seule fois et expire après 7 jours.</small></label>
      <p class="aide">Votre parrain atteste vous connaître. Un modérateur, autre que lui, prend ensuite la décision.</p>
      <button class="btn">Envoyer ma demande</button>${retour}</form>`,
  })[demande.methode](),
};
/* Carte entièrement inventée, sans logo ni modèle officiel */
const carte = () => `<div class="carte" role="img" aria-label="Carte d’exemple fictive"><span class="gus med"></span><div><b>EXEMPLE FICTIF</b><span>Nom : Camille Exemple</span><span>Médecin, SDIS A</span><span>Matricule : <i></i></span></div></div>`;
const dessinerAcces = () => {
  $("#acces").innerHTML = VUES[acces]();
  $$(".onglets button").forEach(b => b.setAttribute("aria-selected", b.dataset.acces === (acces === "invitation" ? "invitation" : "connexion")));
};
const panneau = v => { $("#e-accueil").toggleAttribute("data-panneau", !!v); if (v) { acces = v; etape = 1; dessinerAcces() } $("#e-accueil").scrollTop = 0 };
$("#e-accueil").addEventListener("click", e => { const b = e.target.closest("[data-ouvre]"); if (!b) return; if (b.dataset.ouvre === "connexion" && membre()) location.hash = "salons"; else panneau(b.dataset.ouvre) });
$(".acces").onclick = e => {
  const b = e.target.closest("[data-acces],[data-retour],[data-joindre]"); if (!b) return;
  if (b.dataset.acces) { acces = b.dataset.acces; etape = 1 }
  if (b.dataset.retour) { etape--; codeEnvoye = carteJointe = false }
  if (b.dataset.joindre) carteJointe = true;
  dessinerAcces();
};
const changerSession = v => {
  session = v; $("#vu").value = v; clearTimeout(parole); clearTimeout(prochain);
  if (!membre()) return;
  const n = PERSONAS[v]; if (n === moi) return;
  const i = GENS.indexOf(moi); delete moi.moi; n.moi = true; n.salon = "cafe"; ici = "cafe"; moi = n;
  if (i >= 0) GENS[i] = n; else GENS.unshift(n);
  if (v === "verifie" && !MEMBRES.some(m => m.p === n.p)) { const k = DEMANDES.findIndex(d => d.moi); if (k >= 0) DEMANDES.splice(k, 1); MEMBRES.push({ p: n.p, m: n.m, role: "Membre", etat: "Vérifié", vu: "En ligne" }) }
};
const deconnexion = () => { dlg.close(); changerSession("visiteur"); acces = "connexion"; etape = 1; panneau(""); dessinerAcces(); texte.value = ""; location.hash = "accueil"; router(); dire("Vous êtes déconnecté") };
const deposer = plus => {
  const i = DEMANDES.findIndex(d => d.moi); if (i >= 0) DEMANDES.splice(i, 1);
  DEMANDES.unshift({ id: Date.now(), p: candidat.p, m: candidat.m, methode: demande.methode, t: "à l’instant", moi: true, ...plus });
  etape = 1; codeEnvoye = carteJointe = false; acces = "connexion"; changerSession("attente"); dessinerAcces(); location.hash = "salons";
};
$("#acces").onsubmit = e => {
  e.preventDefault(); const f = e.target.dataset.f;
  if (f === "connexion" && membre()) { location.hash = "salons"; return }
  if (f === "connexion") { changerSession("verifie"); dessinerFacade(true); $("#acces .btn").disabled = true; panneau(""); setTimeout(() => { dessinerAcces(); if (membre() && ecran === "accueil") location.hash = "salons" }, matchMedia("(prefers-reduced-motion:reduce)").matches ? 0 : 1100) }
  if (f === "oubli") { acces = "connexion"; dessinerAcces(); dire("Lien envoyé (simulation)") }
  if (f === "compte") {
    const p = $("#i-pseudo").value.trim();
    if (!p) return;
    if ([...GENS.filter(g => !g.moi), ...MEMBRES.filter(m => m.p !== candidat.p), ...DEMANDES.filter(d => !d.moi)].some(g => g.p.toLowerCase() === p.toLowerCase())) return dire("Ce pseudonyme est déjà pris, essayez-en un autre.");
    connus.delete(candidat.p); candidat.p = p; candidat.m = $("#i-metier").value; candidat.dep = $("#i-voir").checked ? $("#i-dep").value : ""; connus.set(p, candidat);
    etape = 2; dessinerAcces();
  }
  if (f === "methode") { demande.methode = new FormData(e.target).get("methode"); etape = 3; dessinerAcces() }
  if (f === "mail") { if (!codeEnvoye) { codeEnvoye = true; dessinerAcces(); dire("Code envoyé (simulation)") } else deposer({ domaine: "sdis-a.example" }) }
  if (f === "carte" && carteJointe) deposer({});
  if (f === "parrain") deposer({ parrain: "Galénique" });
};

/* ---------- Accès fermé : rien des salons n'est affiché ---------- */
const VERROUS = {
  visiteur: () => ["Cet espace est privé", "Connectez-vous, ou demandez l’accès si vous êtes personnel de santé d’un service d’incendie et de secours.", '<a class="btn" href="#accueil">Aller à la connexion</a>', 100],
  attente: () => { const d = DEMANDES.find(d => d.moi) || { methode: "mail" };
    return ["Inscription en attente de validation", "Un modérateur vérifie votre demande. Vous recevrez un e-mail dès sa décision. D’ici là, les salons restent fermés.", `<ol class="suivi"><li class="fait">Compte créé</li><li class="fait">Preuve reçue : ${METHODES[d.methode].toLowerCase()}</li><li>${d.complement ? "Complément demandé : " + esc(d.complement) : "Décision du modérateur"}</li></ol><div class="btns"><button class="btn2" type="button" data-v="moderer">Voir côté modérateur (maquette)</button><button class="lien" type="button" data-v="annuler">Annuler et effacer mes données</button></div>`, 84] },
  suspendu: () => ["Votre accès est suspendu", "Motif : propos déplacés. Fin de la suspension : dans 24 heures. Vous ne pouvez ni lire ni écrire d’ici là.", '<p class="aide">Une question ? Écrivez à contact@sssm.fr.</p>', 100],
  banni: () => ["Votre accès est fermé", "Votre compte a été banni pour non-respect de la charte. Vous ne pouvez plus lire les salons.", '<p class="aide">Pour contester cette décision, écrivez à contact@sssm.fr.</p>', 100],
};
const dessinerVerrou = () => { const [t, x, suite, h] = (VERROUS[session] || VERROUS.visiteur)();
  $("#e-verrou").innerHTML = `<div><div class="baie"><span class="volet" style="height:${h}%"></span></div><h2>${t}</h2><p>${x}</p>${suite}${session === "visiteur" ? "" : `<div class="pied"><a class="lien" href="https://sssm.fr/">Retour à SSSM.FR</a><button type="button" class="lien" data-sortir="1">Se déconnecter</button></div>`}</div>` };
$("#e-verrou").onclick = e => { const v = e.target.closest("[data-v]")?.dataset.v;
  if (v === "moderer") { changerSession("admin"); if (!DEMANDES.some(d => d.moi)) DEMANDES.unshift({ id: Date.now(), p: candidat.p, m: candidat.m, methode: "mail", domaine: "sdis-a.example", t: "à l’instant", moi: true }); rubrique = "demandes"; location.hash = "admin" }
  if (v === "annuler") { const i = DEMANDES.findIndex(d => d.moi); if (i >= 0) DEMANDES.splice(i, 1); changerSession("visiteur"); location.hash = "accueil"; dire("Demande annulée, données effacées") } };
$("#vu").onchange = e => { changerSession(e.target.value); panneau(""); acces = "connexion"; etape = 1; dessinerAcces(); router() };

/* ---------- Salons ---------- */
const dessinerSalons = () => {
  $("#liste-salons").innerHTML = actifs().map(s => { const g = dans(s.id), n = g.length;
    return `<button type="button" class="salon${s.nonlus ? " nonlu" : ""}" data-salon="${s.id}" ${s.id === ici ? 'aria-current="true"' : ""}>
    <span class="mini" aria-hidden="true"><span class="gens-porte">${g.slice(0, 3).map(x => `<span class="gus ${x.m}"></span>`).join("")}</span><span class="volet" style="height:${n ? Math.max(8, 38 - n * 4) : 100}%"></span></span>
    <span><span class="n">${esc(s.nom)}</span><br><span class="doux">${n ? `<b>${n}</b> ${n > 1 ? "présents" : "présent"}` : "Personne pour l’instant"}</span></span>
    ${s.nonlus ? `<span class="pastille" aria-label="${s.nonlus} non lus">${s.nonlus}</span>` : ""}</button>` }).join("");
  $("#moi").innerHTML = `<div class="qui">${avatar(moi)}<span>${esc(moi.p)}${badge}<br><span class="doux">${METIERS[moi.m]}</span></span></div>
    <div class="deux"><label class="choix-statut ${moi.s}"><span class="pt"></span><select id="mon-statut" aria-label="Mon statut">${Object.entries(STATUTS).map(([k, v]) => `<option value="${k}" ${k === moi.s ? "selected" : ""}>${v}</option>`).join("")}</select></label><button type="button" class="btn2" data-compte="1">Mon compte</button></div>
    ${moi.s === "garde" ? '<p class="doux">Ni lieu, ni horaire, ni équipe affichés.</p>' : ""}
    <div class="sorties"><a href="https://sssm.fr/">Retour à SSSM.FR</a><button type="button" data-sortir="1">Se déconnecter</button></div>`;
};
const metier = g => METIERS[g.m] + (g.dep && g.s !== "garde" ? `, ${esc(g.dep)}` : "");
const dessinerGens = () => {
  const l = dans(ici), autres = dedans().filter(g => g.salon !== ici && !bloques.has(g.p) && salon(g.salon)?.actif);
  $("#gens").innerHTML = `<h3>${l.length ? `${l.length} dans ce salon` : "Personne dans ce salon"}</h3>` + l.map(g => `<button type="button" class="pers ${g.m} ${g.s}" data-fiche="${esc(g.p)}">${avatar(g)}<span><b>${esc(g.p)}${badge}${g.moi ? " (vous)" : ""}</b><span class="metier">${metier(g)}</span>${g.s === "dispo" ? "" : `<span class="doux">, ${STATUTS[g.s].toLowerCase()}</span>`}</span></button>`).join("") +
    `<h3>${autres.length} ailleurs dans La Caserne</h3>` + autres.map(g => `<button type="button" class="pers loin ${g.m}" data-fiche="${esc(g.p)}">${avatar(g)}<span><b>${esc(g.p)}${badge}</b><span class="doux">${esc(salon(g.salon).nom)}</span></span></button>`).join("");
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
    <div class="ent"><button type="button" class="pseudo" data-fiche="${esc(m.p)}">${esc(m.p)}</button>${badge}<span class="doux">${METIERS[g.m]}</span><time>${heure(m.h)}</time></div>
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
  const l = MESSAGES[id]; m.h = new Date(); l.push(m); if (membre()) notifier(id, m);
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

/* Clavier virtuel : la page suit la hauteur réellement visible, la barre du bas s'efface pendant la saisie */
const vv = window.visualViewport;
const caler = () => { if (!vv) return; const bas = enBas(), st = document.documentElement.style; st.setProperty("--haut", Math.round(vv.height) + "px"); st.setProperty("--dec", Math.round(vv.offsetTop) + "px"); if (bas) descendre() };
vv?.addEventListener("resize", caler); vv?.addEventListener("scroll", caler);
texte.onfocus = () => { const bas = enBas(); document.body.classList.add("clavier"); if (bas) descendre(); caler() };
texte.onblur = () => { document.body.classList.remove("clavier"); caler() };
/* Ces boutons ne referment pas le clavier */
$("#composer").addEventListener("pointerdown", e => { if (e.target.closest("button") && document.activeElement === texte) e.preventDefault() });

/* Vie du salon, simulée */
let prochain, parole;
const parler = (id, m, delai = 0) => {
  clearTimeout(parole); clearTimeout(prochain);
  parole = setTimeout(() => {
    if (id === ici) $("#saisie-info").innerHTML = `<i><span></span></i>${esc(m.p)} écrit…`;
    parole = setTimeout(() => { if (id === ici) $("#saisie-info").textContent = ""; if (!bloques.has(m.p)) ajouter(id, m); planifier(6000) }, 1900);
  }, delai);
};
const planifier = d => { clearTimeout(prochain); prochain = setTimeout(() => { const m = ecran === "salons" && DIRECT[ici]?.shift(); if (m) parler(ici, m) }, d) };

/* Mon compte. Notifications : tout est éteint par défaut */
$("#moi").onchange = e => { if (e.target.id === "mon-statut") { moi.s = e.target.value; dessinerSalons(); dessinerGens(); dessinerFil(false) } };
const NOTIFS = { reponse: "Quand on me répond", salon: "À chaque message du salon ouvert", garde: "Silence total quand je suis « De garde »" };
const notifs = { reponse: false, salon: false, garde: true };
try { Object.assign(notifs, JSON.parse(lire("caserne-notifs") || "{}")) } catch {}
const compte = () => ouvrir(`<h2>Mon compte</h2><h3>Notifications</h3><p class="doux">Désactivées par défaut. Jamais de son ni de vibration, et jamais le texte du message.</p>
  ${Object.entries(NOTIFS).map(([k, t]) => `<div class="rang"><span class="g">${t}</span><button type="button" class="inter" role="switch" aria-checked="${notifs[k]}" aria-label="${t}" data-notif="${k}"></button></div>`).join("")}
  <div class="btns"><button type="button" class="btn2" data-parrainer="1">Parrainer un collègue</button>${gestion() ? '<a class="btn2 blien" href="#admin" data-fermer>Administration</a>' : ""}<button type="button" class="btn2" data-fermer>Fermer</button></div>`);
dlg.addEventListener("click", e => { const b = e.target.closest("[data-notif]"); if (!b) return; const k = b.dataset.notif; notifs[k] = !notifs[k]; b.setAttribute("aria-checked", notifs[k]); garder("caserne-notifs", JSON.stringify(notifs)) });
const notifier = (id, m) => {
  if (m.p === moi.p || bloques.has(m.p) || (notifs.garde && moi.s === "garde")) return;
  const vu = id === ici && ecran === "salons" && $("#e-salons").dataset.vue === "chat" && !document.hidden && enBas();
  if (vu) return;
  if (notifs.reponse && m.r != null && MESSAGES[id][m.r]?.p === moi.p) dire(`${m.p} vous a répondu dans « ${salon(id).nom} »`);
  else if (notifs.salon && id === ici) dire(`Nouveau message dans « ${salon(id).nom} »`);
};

/* Fiche, blocage, signalement */
const fiche = p => { const g = qui(p);
  ouvrir(`<div class="fiche ${g.m}">${avatar(g)}<div><h2>${esc(g.p)}${badge}</h2><p>${metier(g)}</p></div></div><p class="doux">${STATUTS[g.s]}. Membre vérifié : un modérateur a contrôlé son appartenance.</p>
  <div class="btns">${g.moi ? "" : `<button class="btn2" type="button" data-bloquer="${esc(p)}">Bloquer</button>`}<button class="btn2" type="button" data-fermer>Fermer</button></div>`) };
const signaler = i => { const m = MESSAGES[ici][i];
  ouvrir(`<form id="f-sig"><h2>Signaler ce message</h2><p class="extrait">${esc(m.x)}</p>${["Patient identifiable", "Information opérationnelle", "Propos déplacés", "Publicité ou spam"].map((t, k) => `<label class="coche"><input type="radio" name="motif" value="${t}" ${k ? "" : "checked"}>${t}</label>`).join("")}<div class="btns"><button class="btn">Envoyer aux modérateurs</button><button class="btn2" type="button" data-fermer>Annuler</button></div></form>`);
  $("#f-sig").onsubmit = e => { e.preventDefault(); SIGNALEMENTS.unshift({ id: Date.now(), p: m.p, salon: salon(ici).nom, x: m.x, motif: new FormData(e.target).get("motif"), par: moi.p, t: "à l’instant", m }); dlg.close(); dessinerAdmin(); dire("Signalement envoyé aux modérateurs") } };
document.addEventListener("click", e => {
  const b = e.target.closest("[data-fiche],[data-bloquer],[data-sig],[data-rep],[data-suppr],[data-vers],[data-compte],[data-sortir],[data-parrainer],#liste-salons [data-salon],#fil [data-salon],[data-annule]");
  if (!b) { const m = e.target.closest(".msg"); if (m) { const o = m.classList.contains("ouvert"); $$(".msg.ouvert").forEach(x => x.classList.remove("ouvert")); m.classList.toggle("ouvert", !o) } return }
  const d = b.dataset;
  if (d.fiche) fiche(d.fiche);
  else if (d.bloquer) { bloques.add(d.bloquer); dlg.close(); tout(); dire(`${d.bloquer} est bloqué : vous ne verrez plus ses messages`) }
  else if (d.sig) signaler(+d.sig);
  else if (d.rep) { reponseA = +d.rep; const m = MESSAGES[ici][reponseA]; $("#cite").innerHTML = `<span>Réponse à <b>${esc(m.p)}</b> : ${esc(m.x)}</span><button type="button" class="lien" data-annule="1">Annuler</button>`; $("#cite").hidden = false; texte.focus() }
  else if (d.annule) annulerReponse();
  else if (d.parrainer) { ouvrir(`<form id="f-par"><h2>Parrainer un collègue</h2><p>Votre parrainage ouvre une demande. Un modérateur prend la décision finale.</p><label class="coche"><input type="checkbox" required>Je connais personnellement cette personne, et j’atteste qu’elle est personnel de santé d’un service d’incendie et de secours.</label><div class="btns"><button class="btn">Créer le code</button><button class="btn2" type="button" data-fermer>Annuler</button></div></form>`);
    $("#f-par").onsubmit = e => { e.preventDefault(); ouvrir(`<h2>Code de parrainage</h2><p class="extrait"><code>PAR-${hasard(4)}-${hasard(2)}</code></p><p>À remettre en main propre. Il sert une seule fois et expire après 7 jours. Trois parrainages au maximum en même temps.</p><div class="btns"><button class="btn2" type="button" data-fermer>Fermer</button></div>`) } }
  else if (d.suppr) { MESSAGES[ici][+d.suppr].suppr = true; dessinerFil(false); dire("Message supprimé") }
  else if (d.vers) { const c = fil.querySelector(`[data-i="${d.vers}"]`); c?.scrollIntoView({ block: "center" }) }
  else if (d.compte) compte();
  else if (d.sortir) deconnexion();
  else if (d.salon) entrer(d.salon);
});

/* ---------- Administration ---------- */
const hasard = n => Array.from({ length: n }, () => "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"[Math.floor(Math.random() * 31)]).join("");
const RUBRIQUES = { apercu: "Vue d’ensemble", demandes: "Demandes d’inscription", signalements: "Signalements", membres: "Membres", domaines: "Domaines approuvés", invitations: "Invitations", salons: "Salons", reglages: "Réglages" };
const MODERATION = ["apercu", "demandes", "signalements", "membres"];
const permis = k => patron() || (session === "moderateur" && MODERATION.includes(k));
const noter = x => JOURNAL.unshift({ t: heure(new Date()), x: `${moi.p} ${x}` });
const htmlSig = s => `<div class="rang"><div class="g"><b>${esc(s.p)}</b> <span class="doux">dans ${esc(s.salon)}, ${esc(s.t)}</span><p class="extrait">${esc(s.x)}</p><span class="etat mal">${esc(s.motif)}</span> <span class="doux">signalé par ${esc(s.par)}</span></div>
  <div class="btns"><button class="btn" type="button" data-a="retirer" data-id="${s.id}">Supprimer le message</button><button class="btn2" type="button" data-a="suspendre" data-p="${esc(s.p)}">Suspendre</button><button class="btn2" type="button" data-a="classer" data-id="${s.id}">Classer sans suite</button></div></div>`;
const preuve = d => ({ mail: `Code confirmé sur <b>${esc(d.domaine)}</b>, domaine approuvé, boîte individuelle.`, carte: patron() ? "Photo de carte jointe, à contrôler." : "Photo de carte jointe. Seules les personnes habilitées peuvent l’ouvrir.", parrain: `Code remis par <b>${esc(d.parrain)}</b>, membre vérifié, qui atteste connaître la personne.` })[d.methode];
const htmlDem = d => `<div class="rang ${d.m}">${avatar({ ...d, s: "absent" })}<div class="g"><b>${esc(d.p)}</b> <span class="doux">${METIERS[d.m]}, ${esc(d.t)}</span><br><span class="etat">${METHODES[d.methode]}</span><br><span class="doux">${preuve(d)}</span>${d.complement ? `<br><span class="etat mal">Complément demandé : ${esc(d.complement)}</span>` : ""}</div>
  <div class="btns"><button class="btn" type="button" ${d.methode === "carte" && !patron() ? 'disabled title="Réservé aux personnes habilitées à voir les justificatifs"' : ""} data-a="${d.methode === "carte" ? "carte" : "valider"}" data-id="${d.id}">${d.methode === "carte" ? "Contrôler la carte" : "Valider"}</button><button class="btn2" type="button" data-a="complement" data-id="${d.id}">Demander un complément</button><button class="btn2" type="button" data-a="refuser" data-id="${d.id}">Refuser</button></div></div>`;
const PAGES = {
  demandes: () => `<h2>Demandes d’inscription</h2><p class="doux">Aucun salon n’est visible avant validation. Une preuve est effacée dès la décision, et au plus tard après 7 jours.</p><div style="margin-top:18px">${DEMANDES.map(htmlDem).join("") || "<h3>Tout est traité</h3><p>Aucune demande en attente.</p>"}</div>`,
  domaines: () => `<h2>Domaines approuvés</h2><p class="doux">Seules les adresses individuelles de ces domaines peuvent servir de preuve. Correspondance exacte, sans sous-domaine.</p>
    <form id="f-dom" class="ajout"><label for="d-nom">Ajouter un domaine</label><input id="d-nom" placeholder="sdis-d.example" autocomplete="off" autocapitalize="off" spellcheck="false" required><button class="btn">Approuver</button></form>
    ${DOMAINES.map((d, i) => `<div class="rang"><div class="g"><code>${esc(d)}</code></div><button class="btn2" type="button" data-a="retirer-domaine" data-id="${i}">Retirer</button></div>`).join("")}`,
  apercu: () => { const max = Math.max(...HEURES), n = GENS.length;
    return `<h2>Vue d’ensemble</h2><p class="doux">Bêta fermée, chiffres fictifs.</p>
    <div class="chiffres"><div><b>${n}</b>connectés maintenant</div><div><b>27</b>membres sur ${capacite}</div><div><b>${DEMANDES.length}</b>demandes d’inscription</div><div><b>${SIGNALEMENTS.length}</b>signalements à traiter</div></div>
    <h3>La Caserne vit surtout en soirée</h3><p class="doux">Personnes connectées par heure, hier</p>
    <div class="barres" role="img" aria-label="Fréquentation par heure, maximum ${max} personnes à 21 h">${HEURES.map((v, h) => `<div class="${v === max ? "pic" : ""}" title="${h} h : ${v}">${v === max ? `<em>${v}</em>` : ""}<i style="height:${v / max * 78}%"></i><span>${h % 6 ? "" : h + " h"}</span></div>`).join("")}</div>
    ${SIGNALEMENTS.length || DEMANDES.length ? `<h3>À traiter en premier</h3>${SIGNALEMENTS.length ? htmlSig(SIGNALEMENTS[0]) : ""}${DEMANDES.length ? htmlDem(DEMANDES[0]) : ""}` : ""}
    <h3>Journal de modération</h3>${JOURNAL.map(j => `<div class="rang"><span class="doux" style="width:52px">${esc(j.t)}</span><span class="g">${esc(j.x)}</span></div>`).join("")}` },
  signalements: () => `<h2>Signalements</h2><p class="doux">Un message signalé est mis de côté jusqu’à la décision, même après ${conservation}.</p>${SIGNALEMENTS.map(htmlSig).join("") || '<h3>Tout est traité</h3><p>Aucun signalement en attente.</p>'}`,
  membres: () => `<h2>Membres</h2><p class="doux">Extrait de la liste. Ni nom réel, ni e-mail, ni justificatif n’apparaissent ici.</p>${DEMANDES.map(d => `<div class="rang ${d.m}">${avatar({ ...d, s: "absent" })}<div class="g"><b>${esc(d.p)}</b><br><span class="doux">${METIERS[d.m]}, demande ${esc(d.t)}</span></div><span class="etat">En attente</span><button class="btn2" type="button" data-a="voir-demandes">Voir la demande</button></div>`).join("")}${MEMBRES.map((m, i) => `<div class="rang ${m.m}">${avatar({ ...m, s: m.vu === "En ligne" ? "dispo" : "absent" })}<div class="g"><b>${esc(m.p)}${m.etat === "Vérifié" ? badge : ""}</b><br><span class="doux">${METIERS[m.m]}, ${esc(m.vu.toLowerCase())}</span></div><span class="etat ${m.etat === "Vérifié" ? "bien" : "mal"}">${m.etat}</span>
    ${m.p !== moi.p ? `<select ${patron() ? "" : "disabled"} aria-label="Rôle de ${esc(m.p)}" data-role="${i}" style="width:150px">${["Membre", "Modérateur", "Administrateur"].map(r => `<option ${r === m.role ? "selected" : ""}>${r}</option>`).join("")}</select>
    <div class="btns">${m.etat === "Vérifié" ? `<button class="btn2" type="button" data-a="suspendre" data-p="${esc(m.p)}">Suspendre</button>` : `<button class="btn2" type="button" data-a="retablir" data-p="${esc(m.p)}">Rétablir</button>`}${m.etat === "Banni" || !patron() ? "" : `<button class="btn2" type="button" data-a="bannir" data-p="${esc(m.p)}">Bannir</button>`}</div>` : `<span class="doux">Vous, ${m.role.toLowerCase()}</span>`}</div>`).join("")}`,
  invitations: () => `<h2>Invitations</h2><p class="doux">Un code permet de déposer une demande, pas d’entrer dans les salons. Il sert une seule fois et expire après 14 jours.</p>
    <div class="chiffres"><div><b>27</b>places prises</div><div><b>${Math.max(0, capacite - 27)}</b>places restantes</div></div><p style="margin:20px 0"><button class="btn" type="button" data-a="inviter">Créer une invitation</button></p>
    ${INVITATIONS.map((v, i) => `<div class="rang"><div class="g"><code>${v.code}</code><br><span class="doux">${v.pour}, créée le ${v.date}</span></div><span class="etat ${v.etat === "Utilisée" ? "bien" : v.etat === "En attente" ? "" : "mal"}">${v.etat}</span>${v.etat === "En attente" ? `<button class="btn2" type="button" data-a="revoquer" data-id="${i}">Révoquer</button>` : ""}</div>`).join("")}`,
  salons: () => `<h2>Salons</h2><p class="doux">Un salon fermé disparaît de l’accueil et de la liste. Les membres pourront plus tard proposer un salon permanent ou temporaire, ouvert après votre accord.</p>${SALONS.map(s => `<div class="rang"><button type="button" class="inter" role="switch" aria-checked="${s.actif}" aria-label="${esc(s.nom)}" data-a="basculer" data-id="${s.id}" ${s.id === "cafe" ? "disabled" : ""}></button><div class="g"><b>${esc(s.nom)}</b><br><span class="doux">${s.id === "cafe" ? "Salon d’arrivée, toujours ouvert" : s.actif ? "Ouvert" : "Fermé"}</span></div><span class="doux">${pluriel(dans(s.id).length, "présent", "présents")}</span></div>`).join("")}`,
  reglages: () => `<h2>Réglages</h2><p class="doux">Les changements s’appliquent tout de suite dans la maquette.</p>
    <div class="reglage"><label for="r-cons">Conservation des messages<br><small>Au-delà, ils sont effacés définitivement.</small></label><select id="r-cons">${["24 heures", "72 heures", "7 jours", "14 jours", "30 jours"].map(v => `<option ${v === conservation ? "selected" : ""}>${v}</option>`).join("")}</select></div>
    <div class="reglage"><label for="r-cap">Nombre maximal de membres<br><small>La bêta vise 15 à 30 personnes.</small></label><select id="r-cap">${[30, 50, 100].map(v => `<option ${v === capacite ? "selected" : ""}>${v}</option>`).join("")}</select></div>
    <div class="reglage"><label for="r-freq">Limite d’envoi<br><small>Freine le spam sans gêner une vraie conversation.</small></label><select id="r-freq"><option>10 messages par minute</option><option>20 messages par minute</option></select></div>`,
};
const dessinerAdmin = () => {
  if (!gestion()) { $("#menu-admin").innerHTML = ""; $("#page-admin").innerHTML = '<h2>Accès réservé</h2><p>L’administration est ouverte aux modérateurs et aux administrateurs. Aucune donnée n’est chargée.</p><p style="margin-top:18px"><a class="btn2 blien" href="#salons">Revenir à La Caserne</a></p>'; return }
  if (!permis(rubrique)) rubrique = "apercu";
  $("#menu-admin").innerHTML = Object.entries(RUBRIQUES).filter(([k]) => permis(k)).map(([k, v]) => `<button type="button" data-r="${k}" ${k === rubrique ? 'aria-current="page"' : ""}>${v}${{ signalements: SIGNALEMENTS, demandes: DEMANDES }[k]?.length ? `<span class="pastille">${(k === "demandes" ? DEMANDES : SIGNALEMENTS).length}</span>` : ""}</button>`).join("");
  $("#page-admin").innerHTML = PAGES[rubrique]();
};
$("#menu-admin").onclick = e => { const b = e.target.closest("[data-r]"); if (b) { rubrique = b.dataset.r; dessinerAdmin(); $("#page-admin").scrollTop = 0; $("#menu-admin [aria-current]").scrollIntoView({ block: "nearest", inline: "center" }) } };
const etat = (p, v) => { const m = MEMBRES.find(x => x.p === p); if (m) m.etat = v; else MEMBRES.push({ p, m: qui(p).m, role: "Membre", etat: v, vu: "En ligne" }) };
const sortir = p => { const i = GENS.findIndex(g => g.p === p && !g.moi); if (i >= 0) GENS.splice(i, 1) };
const trancher = (d, oui, motif) => {
  DEMANDES.splice(DEMANDES.indexOf(d), 1);
  if (oui && !MEMBRES.some(m => m.p === d.p)) MEMBRES.splice(1, 0, { p: d.p, m: d.m, role: "Membre", etat: "Vérifié", vu: "Jamais connecté" });
  noter(`a ${oui ? "validé" : "refusé"} ${d.p} (${METHODES[d.methode].toLowerCase()}${motif ? ", " + motif.toLowerCase() : ""})`);
  dire(oui ? `${d.p} est vérifié, preuve effacée` : `Demande refusée, données de ${d.p} effacées`);
  if (oui && d.moi) { ouvrir(`<h2>${esc(d.p)} est membre vérifié</h2><p>La preuve est effacée. Un e-mail l’en informe.</p><div class="btns"><button type="button" class="btn" id="b-place">Entrer à sa place (maquette)</button><button type="button" class="btn2" data-fermer>Rester ici</button></div>`); $("#b-place").onclick = () => { dlg.close(); changerSession("verifie"); location.hash = "salons" } }
};
$("#page-admin").onsubmit = e => {
  e.preventDefault(); const d = $("#d-nom").value.trim().toLowerCase().replace(/^@/, "");
  if (!/^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$/.test(d)) return dire("Saisissez un domaine complet, comme sdis-d.example");
  if (WEBMAILS.includes(d)) return dire("Messagerie grand public : ce domaine ne prouve rien");
  if (DOMAINES.includes(d)) return dire("Ce domaine est déjà approuvé");
  DOMAINES.push(d); noter(`a approuvé le domaine ${d}`); dessinerAdmin(); dire("Domaine approuvé");
};
$("#page-admin").onclick = e => {
  const b = e.target.closest("[data-a]"); if (!b || !gestion()) return; const { a, id, p } = b.dataset;
  const otee = () => SIGNALEMENTS.splice(SIGNALEMENTS.findIndex(s => s.id === +id), 1)[0];
  if (a === "retirer") { const s = otee(); if (s.m) s.m.suppr = true; noter(`a supprimé un message (${s.motif.toLowerCase()})`); dire("Message supprimé") }
  if (a === "classer") { otee(); noter("a classé un signalement sans suite"); dire("Signalement classé") }
  if (a === "suspendre") { etat(p, "Suspendu"); sortir(p); noter(`a suspendu ${p}`); dire(`${p} est suspendu`) }
  if (a === "retablir") { etat(p, "Vérifié"); noter(`a rétabli ${p}`); dire(`${p} est rétabli`) }
  if (a === "bannir") return ouvrir(`<h2>Bannir ${esc(p)} ?</h2><p>Ses sessions seront fermées, et son invitation ne pourra plus servir.</p><div class="btns"><button class="btn" type="button" id="b-ban">Bannir</button><button class="btn2" type="button" data-fermer>Annuler</button></div>`), $("#b-ban").onclick = () => { etat(p, "Banni"); sortir(p); noter(`a banni ${p}`); dlg.close(); dessinerAdmin(); tout(); dire(`${p} est banni`) };
  if (a === "inviter") { INVITATIONS.unshift({ code: `CAS-${hasard(4)}-${hasard(2)}`, pour: "Sans groupe", etat: "En attente", date: new Date().toLocaleDateString("fr-FR", { day: "numeric", month: "short" }) }); noter("a créé une invitation"); dire("Invitation créée") }
  if (a === "voir-demandes") rubrique = "demandes";
  if (a === "retirer-domaine") { const [d] = DOMAINES.splice(+id, 1); noter(`a retiré le domaine ${d}`); dire("Domaine retiré") }
  const dem = DEMANDES.find(d => d.id === +id);
  if (a === "valider") trancher(dem, true);
  if (a === "carte") { ouvrir(`<form id="f-carte"><h2>Contrôler la carte</h2>${carte()}${["La photo et le nom sont lisibles", "La profession est une profession de santé", "Le SDIS est identifié", "La carte paraît authentique et valide"].map(t => `<label class="coche"><input type="checkbox" required>${t}</label>`).join("")}<p class="aide">La consultation est inscrite au journal. La photo sera effacée dès votre décision.</p><div class="btns"><button class="btn">Valider</button><button class="btn2" type="button" data-fermer>Fermer</button></div></form>`); if (!patron()) return dlg.close(); noter(`a consulté le justificatif de ${dem.p}`);
    $("#f-carte").onsubmit = e => { e.preventDefault(); dlg.close(); trancher(dem, true); dessinerAdmin(); tout() } }
  if (a === "complement" || a === "refuser") { const non = a === "refuser";
    ouvrir(`<form id="f-dec"><h2>${non ? "Refuser la demande" : "Demander un complément"}</h2><p>${esc(dem.p)} recevra ce motif par e-mail.</p>${(non ? ["Appartenance non établie", "Profession hors du champ de La Caserne", "Demande en double"] : ["photo illisible", "profession à préciser", "autre preuve nécessaire"]).map((t, k) => `<label class="coche"><input type="radio" name="motif" value="${t}" ${k ? "" : "checked"}>${t[0].toUpperCase() + t.slice(1)}</label>`).join("")}<div class="btns"><button class="btn">${non ? "Refuser" : "Envoyer"}</button><button class="btn2" type="button" data-fermer>Annuler</button></div></form>`);
    $("#f-dec").onsubmit = e => { e.preventDefault(); const motif = new FormData(e.target).get("motif"); dlg.close(); if (non) trancher(dem, false, motif); else { dem.complement = motif; noter(`a demandé un complément à ${dem.p}`); dire("Complément demandé") } dessinerAdmin() } }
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
  if (ecran === "salons" && !membre()) ecran = "verrou";
  $$(".ecran").forEach(x => x.hidden = x.id !== "e-" + ecran);
  $$(".demo nav a").forEach(a => a.toggleAttribute("aria-current", a.hash === "#" + (ecran === "verrou" ? "salons" : ecran)));
  if (ecran === "accueil") { dessinerFacade(); dessinerAcces(); $(".cta-tel .btn").textContent = membre() ? "Entrer dans La Caserne" : "Se connecter"; $$(".cta-tel .btn2,.onglets").forEach(e => e.hidden = membre()); $(".cta-tel").classList.toggle("seul", membre()) }
  if (ecran === "salons") { tout(); vue("chat"); planifier(3500) }
  if (ecran === "verrou") dessinerVerrou();
  if (ecran === "admin") dessinerAdmin();
};
addEventListener("hashchange", router);
$("#vu").value = session; boutonTheme(); dessinerAcces(); router();
}
