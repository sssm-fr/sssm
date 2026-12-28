/* La Caserne : application reliée à Supabase. Les droits sont contrôlés par la base ; la page ne fait qu'afficher. */
{
const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const lire = k => { try { return localStorage.getItem(k) } catch { return null } };
const garder = (k, v) => { try { v === null ? localStorage.removeItem(k) : localStorage.setItem(k, v) } catch {} };
const pluriel = (n, un, des) => `${n} ${n > 1 ? des : un}`;
const heure = d => new Date(d).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
const jourHeure = d => new Date(d).toLocaleString("fr-FR", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" });
const METIERS = { medecin: "Médecin", infirmier: "Infirmier", pharmacien: "Pharmacien", veterinaire: "Vétérinaire", psychologue: "Psychologue", autre: "Autre profession de santé" };
const TEINTE = { medecin: "med", infirmier: "inf", pharmacien: "pha", veterinaire: "vet", psychologue: "psy", autre: "aut" };
const STATUTS = { dispo: "Disponible", garde: "De garde", occupe: "Occupé", absent: "Absent" };
const METHODES = { mail: "E-mail institutionnel", carte: "Carte professionnelle", parrain: "Parrainage", fondateur: "Fondateur" };
const MOTIFS = { patient: "Patient identifiable", operationnel: "Information opérationnelle", propos: "Propos déplacés", spam: "Publicité ou spam" };
const COURTS = { autres: "Autres professions", formation: "Formation et pratiques" };
const SMILEYS = ["😀", "😄", "😂", "🙂", "😉", "😅", "😴", "🥱", "😎", "🤔", "🙃", "😬", "👍", "👏", "🙏", "💪", "❤️", "🎉", "☕", "🍵", "🥐", "🍰", "🌙", "🚒"];
const badge = '<svg class="vf" role="img" aria-label="Membre vérifié"><title>Membre vérifié</title><use href="#vf"/></svg>';

/* ---------- Démarrage et garde-fous ---------- */
const cfg = window.CASERNE || {};
const cleInterdite = c => { if (/^sb_secret_/.test(c)) return true; try { return JSON.parse(atob(c.split(".")[1].replace(/-/g, "+").replace(/_/g, "/"))).role !== "anon" } catch { return false } };
const prete = !!(cfg.url && cfg.cle) && !cleInterdite(cfg.cle);
if (cfg.cle && cleInterdite(cfg.cle)) console.error("La Caserne : clé secrète détectée dans configuration.js. Retirez-la et révoquez-la.");
/* Poste partagé en caserne : par défaut la session s'arrête à la fermeture de l'onglet */
const coffre = {
  getItem: k => { try { return sessionStorage.getItem(k) ?? localStorage.getItem(k) } catch { return null } },
  setItem: (k, v) => { try { if (lire("caserne-rester") === "1") { localStorage.setItem(k, v); sessionStorage.removeItem(k) } else { sessionStorage.setItem(k, v); localStorage.removeItem(k) } } catch {} },
  removeItem: k => { try { sessionStorage.removeItem(k); localStorage.removeItem(k) } catch {} },
};
const sb = prete ? supabase.createClient(cfg.url, cfg.cle, { auth: { storage: coffre, detectSessionInUrl: false, autoRefreshToken: true } }) : null;

let compte = null, ecran = "", ici = null, salons = [], presents = [], profils = new Map(), fil = [], dernier = 0, finHistorique = false, nonLus = new Map(), bloques = new Set();
let reponseA = null, acces = "connexion", etape = 1, adresse = "", codeMail = false, image = null, rubrique = "apercu", aal2 = false, totalPublic = null;
let canaux = new Map(), minuteurs = [], generation = 0;
const membre = () => compte?.statut === "verifie";
const dedans = () => membre() && compte.ouvert;
const equipe = () => membre() && (compte.moderateur || compte.verificateur);

const traduire = e => {
  const m = e?.message || "";
  if (e?.code === "PT429" || e?.status === 429 || /rate limit|Trop rapide/i.test(m)) return "Trop de tentatives, patientez un instant.";
  if (/Invalid login credentials/i.test(m)) return "Adresse ou mot de passe incorrect.";
  if (/Password should|weak_password/i.test(m) || e?.code === "weak_password") return "Mot de passe trop faible : 12 caractères au minimum.";
  if (/expired|invalid.*(token|otp)|otp/i.test(m)) return "Code incorrect ou expiré.";
  if (/Database error saving new user/i.test(m)) return "Inscription impossible : vérifiez le code d’invitation, ou choisissez un autre pseudonyme.";
  if (/captcha/i.test(m) || e?.code === "captcha_failed") return "Vérification anti-robot refusée. Réessayez.";
  if (/Failed to fetch|NetworkError|Load failed/i.test(m)) return "Connexion impossible. Vérifiez votre réseau.";
  if (e?.code === "42501") return "Action refusée.";
  if (e?.code === "P0001" && m.length < 160) return m; // messages rédigés dans la base
  return /[éèàêç’]|obligatoire|invalide|maximum/i.test(m) && m.length < 140 ? m : "Une erreur est survenue. Réessayez.";
};
let minuteurDire;
const dire = t => { const e = $("#toast"); e.textContent = t; e.classList.add("on"); clearTimeout(minuteurDire); minuteurDire = setTimeout(() => e.classList.remove("on"), 3200) };
/* Appelle une fonction de la base. Un refus de droits fait relire le compte : il a pu être suspendu entre-temps */
const rpc = async (nom, args) => { const { data, error } = await sb.rpc(nom, args); if (error) { if (error.code === "42501") setTimeout(relireCompte); throw error } return data };
const tenter = async (f, bouton) => { if (bouton) bouton.disabled = true; try { return await f() ?? true } catch (e) { dire(traduire(e)); return false } finally { if (bouton?.isConnected) bouton.disabled = false } };

const dlg = $("#dlg"); let auFermer = null;
const ouvrir = (html, fin) => { auFermer?.(); auFermer = fin || null; dlg.innerHTML = html; if (!dlg.open) dlg.showModal() };
dlg.addEventListener("click", e => { if (e.target === dlg || e.target.closest("[data-fermer]")) dlg.close() });
dlg.addEventListener("close", () => { auFermer?.(); auFermer = null; dlg.innerHTML = "" });

/* Thème */
const sombre = () => { const t = document.documentElement.dataset.theme; return t ? t === "dark" : matchMedia("(prefers-color-scheme:dark)").matches };
const boutonTheme = () => { const s = sombre(), b = $("#theme"); b.setAttribute("aria-label", s ? "Passer en mode clair" : "Passer en mode sombre");
  b.innerHTML = s ? '<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.600 5.600 7 7M17 17l1.400 1.400M18.400 5.600 17 7M7 17l-1.400 1.400"/></svg>' : '<svg viewBox="0 0 24 24"><path d="M20 14.500A8.500 8.500 0 0 1 9.500 4a8.500 8.500 0 1 0 10.500 10.500z"/></svg>' };
if (["light", "dark"].includes(lire("caserne-theme"))) document.documentElement.dataset.theme = lire("caserne-theme");
const changerTheme = () => { const t = sombre() ? "light" : "dark"; document.documentElement.dataset.theme = t; garder("caserne-theme", t); boutonTheme() };
$("#theme").onclick = changerTheme;

const initiales = p => { const m = p.split(/[\s’']+/).filter(w => w.length > 2); return ((m[0] || p)[0] + (m[1] ? m[1][0] : "")).toUpperCase() };
const ANCIEN = { pseudo: "Ancien membre", metier: "autre", presence: "absent" };
const qui = id => profils.get(id) || ANCIEN;
const avatar = (g, tag = "span", attr = "") => `<${tag} class="av ${TEINTE[g.metier] || "aut"} ${STATUTS[g.presence] ? g.presence : "absent"}" ${attr}>${esc(initiales(g.pseudo))}<span class="pt"></span></${tag}>`;
const dans = id => presents.filter(p => p.salon_id === id && profils.has(p.id)).map(p => profils.get(p.id));
/* Les hauteurs passent par le script : la page interdit les styles écrits dans le HTML */
const hauteurs = racine => racine.querySelectorAll("[data-h]").forEach(e => { e.style.height = e.dataset.h + "%" });
const largeurs = racine => racine.querySelectorAll("[data-l]").forEach(e => { e.style.width = e.dataset.l + "%" });

/* ---------- Accueil ---------- */
const dessinerFacade = (anime = false) => {
  const v = dedans() && salons.length, l = v ? salons : (cfg.portes || []).map(nom => ({ nom }));
  $("#nb-total").textContent = v ? pluriel(presents.length, "personne est là en ce moment", "personnes sont là en ce moment") : totalPublic ? `${totalPublic} personnes sont là en ce moment` : prete ? "La Caserne" : "Ouverture prochaine";
  $("#portes").classList.toggle("cinq", l.length === 5);
  $("#portes").innerHTML = l.map((s, i) => { const g = v ? dans(s.id) : [], court = COURTS[s.code] || s.nom.replace(/ de santé$| professionnelles$/, "");
    return `<button type="button" class="porte" ${v ? `data-salon="${s.id}"` : "disabled"} aria-label="${esc(s.nom)}, ${v ? pluriel(g.length, "présent", "présents") : "réservé aux membres"}"><span class="baie">${v ? `<span class="gens-porte">${g.slice(0, l.length === 5 && !i ? 9 : 5).map(x => `<span class="gus ${TEINTE[x.metier]}"></span>`).join("")}</span>` : ""}<span class="volet${v && !g.length ? " eteint" : ""}" data-h="${v ? (g.length ? Math.max(14, 62 - g.length * 7) : 100) : 88}"></span>${v ? `<span class="compte">${g.length}</span>` : ""}</span><span class="nom"><span class="long">${esc(s.nom)}</span><span class="court">${esc(court)}</span></span></button>` }).join("");
  if (anime) { $$("#portes .volet").forEach(e => e.style.height = "88%"); $("#portes").getBoundingClientRect() }
  hauteurs($("#portes"));
};
$("#portes").onclick = e => { const b = e.target.closest("[data-salon]"); if (b) { ici = b.dataset.salon; location.hash = "salons" } };

/* Turnstile (anti-robot). Chargé seulement quand on commence à remplir un formulaire : un simple visiteur n'est pas signalé à Cloudflare.
   Le contrôle réel est fait par Supabase ; un jeton sert une seule fois et vit cinq minutes. */
const protege = !!cfg.captcha && cfg.captcha.length <= 30; // une clé secrète est plus longue
if (cfg.captcha && !protege) console.error("La Caserne : la clé Turnstile de configuration.js ressemble à une clé secrète. Retirez-la et renouvelez-la.");
const zoneCaptcha = () => protege ? '<div class="captcha"></div>' : "";
let jeton = "", widget = null, charge = null, attentes = [];
const abandonner = () => { attentes.forEach(a => a("")); attentes = [] };
const chargerTurnstile = () => charge ||= new Promise((ok, ko) => { if (window.turnstile) return ok(); const s = document.createElement("script"); s.src = "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"; s.onload = ok; s.onerror = () => { charge = null; s.remove(); ko() }; document.head.append(s) });
const retirerCaptcha = () => { if (widget !== null) try { window.turnstile?.remove(widget) } catch {} widget = null; jeton = ""; abandonner() };
const poserCaptcha = async () => { const z = $("#acces .captcha"); if (!protege || !z || widget !== null || z.dataset.pose) return; z.dataset.pose = "1";
  try { await chargerTurnstile() } catch { delete z.dataset.pose; return abandonner() } if (!z.isConnected) return;
  widget = window.turnstile.render(z, { sitekey: cfg.captcha, language: "fr", theme: sombre() ? "dark" : "light", size: "flexible", action: "caserne",
    callback: t => { if (attentes.length) attentes.shift()(t); else jeton = t }, "expired-callback": () => { jeton = "" }, "error-callback": () => { jeton = ""; abandonner() } }) };
$("#acces").addEventListener("focusin", e => { if (e.target.closest("form")?.querySelector(".captcha")) poserCaptcha() });
/* Rend un jeton neuf, en attendant au besoin que la vérification se termine */
const obtenirJeton = async () => { if (!protege) return ""; let t = jeton; jeton = "";
  if (!t) { dire("Vérification anti-robot en cours…"); const p = new Promise(r => attentes.push(r)); poserCaptcha(); t = await Promise.race([p, new Promise(r => setTimeout(r, 60000, ""))]) }
  if (!t) throw { message: "La vérification anti-robot n’a pas abouti. Désactivez un éventuel bloqueur, puis réessayez.", code: "P0001" }; return t };
const relancerCaptcha = () => { jeton = ""; if (widget !== null) try { window.turnstile.reset(widget) } catch {} };
const opt = async o => { const t = await obtenirJeton(); return t ? { ...o, captchaToken: t } : o };
const tete = t => `<p class="aide">Étape ${etape} sur 3</p><h2>${t}</h2>`;
const champMdp = (id, nouveau) => `<label>Mot de passe<input id="${id}" type="password" required minlength="${nouveau ? 12 : 1}" autocomplete="${nouveau ? "new-password" : "current-password"}">${nouveau ? "<small>12 caractères au minimum.</small>" : ""}</label>`;
const VUES = {
  indisponible: () => `<div><h2>Ouverture prochaine</h2><p>La Caserne prépare sa bêta, réservée aux personnels de santé des sapeurs-pompiers. Pour vous porter candidat, écrivez-nous avec votre profession et votre service.</p><p class="lien">${esc(cfg.contact || "contact@sssm.fr")}</p><p class="aide">N’envoyez ni carte professionnelle, ni matricule.</p></div>`,
  connecte: () => `<div><h2>Bonjour ${esc(compte.pseudo)}</h2><p>Vous êtes connecté.</p><div class="btns"><a class="btn blien" href="#salons">Entrer dans La Caserne</a></div><button type="button" class="lien" data-sortir="1">Se déconnecter</button></div>`,
  connexion: () => `<form data-f="connexion"><h2>Bon retour parmi nous</h2><label>Adresse e-mail<input id="c-mail" type="email" required autocomplete="username" value="${esc(adresse)}"></label>${champMdp("c-mdp")}
    <label class="coche"><input type="checkbox" id="c-rester">Rester connecté sur cet appareil. À éviter sur un poste partagé.</label>${zoneCaptcha()}<button class="btn">Entrer dans La Caserne</button><button type="button" class="lien" data-acces="oubli">Mot de passe oublié</button></form>`,
  oubli: () => `<form data-f="oubli"><h2>Nouveau mot de passe</h2><p>Nous vous enverrons un code pour en choisir un autre.</p><label>Adresse e-mail<input id="o-mail" type="email" required autocomplete="username" value="${esc(adresse)}"></label>${zoneCaptcha()}<button class="btn">Recevoir un code</button><button type="button" class="lien" data-acces="connexion">Revenir à la connexion</button></form>`,
  nouveau: () => `<form data-f="nouveau"><h2>Choisir un nouveau mot de passe</h2><p>Si un compte existe pour cette adresse, un code vient de partir.</p><label>Code reçu<input id="n-code" inputmode="numeric" autocomplete="one-time-code" required maxlength="10"></label>${champMdp("n-mdp", true)}<button class="btn">Enregistrer</button><button type="button" class="lien" data-acces="connexion">Revenir à la connexion</button></form>`,
  confirmer: () => `<form data-f="confirmer"><h2>Vérifiez votre boîte mail</h2><p>Un code vient de partir vers ${esc(adresse)}. Cette adresse ne sera jamais visible des autres membres.</p><label>Code reçu<input id="f-code" inputmode="numeric" autocomplete="one-time-code" required maxlength="10"></label>${zoneCaptcha()}<button class="btn">Confirmer mon adresse</button><button type="button" class="lien" data-renvoyer="1">Renvoyer le code</button></form>`,
  invitation: () => ETAPES[etape](),
};
const ETAPES = {
  1: () => `<form data-f="compte">${tete("Demander à rejoindre La Caserne")}<label>Code d’invitation à la bêta<input id="i-code" required autocomplete="off" autocapitalize="characters" maxlength="120" placeholder="CAS-XXXX-XXXX-XXXX"></label>
    <label>Adresse e-mail<input id="i-mail" type="email" required autocomplete="username"><small>Pour vous connecter. Jamais visible des autres membres.</small></label>${champMdp("i-mdp", true)}
    <label>Pseudonyme<input id="i-pseudo" minlength="3" maxlength="24" required autocomplete="off"><small>Seul nom visible. Évitez votre vrai nom.</small></label>
    <label>Profession<select id="i-metier" required><option value="">Choisir</option>${Object.entries(METIERS).map(([k, v]) => `<option value="${k}">${v}</option>`).join("")}</select></label>
    <label class="coche"><input type="checkbox" required>J’accepte la charte et la politique de confidentialité : aucune donnée de patient, aucune information opérationnelle, du respect.</label>${zoneCaptcha()}<button class="btn">Continuer</button></form>`,
  2: () => `<form data-f="methode">${tete("Choisir un mode de vérification")}${compte?.refuse ? `<p class="erreur">Votre demande précédente a été refusée : ${esc(compte.motif)}</p>` : ""}<p>L’inscription seule n’ouvre pas les salons. Montrez-nous que vous êtes du métier, une personne habilitée validera.</p>
    ${[["mail", "Mon e-mail de SDIS, BSPP ou BMPM", "Le plus rapide. Adresse individuelle uniquement."], ["carte", "Ma carte professionnelle", "Si vous n’avez pas d’e-mail institutionnel."], ["parrain", "Un collègue me parraine", "Un membre vérifié vous remet un code."]].map(([k, a, b], i) => `<label class="choix"><input type="radio" name="methode" value="${k}" ${i ? "" : "checked"}><span>${a}<small>${b}</small></span></label>`).join("")}
    <button class="btn">Continuer</button><button type="button" class="lien" data-sortir="1">Se déconnecter</button></form>`,
  3: () => PREUVES[methode](),
};
let methode = "mail";
const retour = '<button type="button" class="lien" data-retour="1">Choisir un autre mode</button>';
const PREUVES = {
  mail: () => codeMail ? `<form data-f="code-mail">${tete("Votre code")}<label>Code reçu sur votre messagerie professionnelle<input id="m-code" inputmode="numeric" autocomplete="one-time-code" required maxlength="8"><small>Valable 15 minutes, cinq essais.</small></label><button class="btn">Envoyer ma demande</button>${retour}</form>`
    : `<form data-f="mail">${tete("Votre e-mail institutionnel")}<label>Adresse individuelle<input id="m-mail" type="email" required autocomplete="off"><small>Elle sert une seule fois. Nous ne gardons que le domaine et une empreinte, pour éviter les doublons.</small></label><button class="btn">Recevoir un code</button>${retour}<p class="aide">Les boîtes partagées (contact@, secretariat@) ne sont pas acceptées.</p></form>`,
  carte: () => `<form data-f="carte">${tete("Votre carte professionnelle")}<p>Laissez visibles votre photo, votre nom, votre profession et votre service. <b>Cachez le reste, matricule compris</b> : glissez le doigt sur la photo pour noircir.</p>
    ${image ? '<canvas class="masquage" id="masquage" aria-label="Photo de la carte, glissez pour noircir une zone"></canvas><button type="button" class="lien" data-reprendre="1">Reprendre la photo</button>' : '<label class="btn2 blien">Choisir une photo<input id="k-fichier" type="file" accept="image/*" hidden></label>'}
    <p class="aide">Deux personnes au plus peuvent la voir. Elle devient illisible dès la décision, puis est effacée. Jamais gardée plus de 7 jours.</p><button class="btn" ${image ? "" : "disabled"}>Envoyer ma demande</button>${retour}</form>`,
  parrain: () => `<form data-f="parrain">${tete("Votre code de parrainage")}<label>Code remis par votre collègue<input id="p-code" required autocomplete="off" autocapitalize="characters" maxlength="120" placeholder="PAR-XXXX-XXXX-XXXX"></label><p class="aide">Une personne habilitée, autre que votre parrain, prend ensuite la décision.</p><button class="btn">Envoyer ma demande</button>${retour}</form>`,
};
const dessinerAcces = () => {
  const enDemande = compte?.statut === "en_attente", vue = !prete ? "indisponible" : membre() ? "connecte" : acces;
  retirerCaptcha(); $("#acces").innerHTML = VUES[vue]();
  $(".onglets").hidden = !prete || !!compte;
  $$(".onglets button").forEach(b => b.setAttribute("aria-selected", (b.dataset.acces === "invitation") === (acces === "invitation" || acces === "confirmer")));
  const [un, deux] = $$(".cta-tel button"); un.textContent = membre() ? "Entrer dans La Caserne" : enDemande ? "Poursuivre ma demande" : prete ? "Se connecter" : "Devenir candidat"; deux.hidden = !prete || !!compte; $(".cta-tel").classList.toggle("seul", deux.hidden);
  if (image && $("#masquage")) dessinerMasquage();
};
const panneau = v => { $("#e-accueil").toggleAttribute("data-panneau", !!v); $("#e-accueil").scrollTop = 0 };
$("#e-accueil").addEventListener("click", async e => {
  const b = e.target.closest("[data-ouvre],[data-acces],[data-retour],[data-reprendre],[data-renvoyer]"); if (!b) return; const d = b.dataset;
  if ("ouvre" in d) { if (d.ouvre === "connexion" && compte) { location.hash = "salons"; if (ecran !== "accueil") return; router(); return } if (d.ouvre && !compte) { acces = d.ouvre; etape = 1; dessinerAcces() } return panneau(d.ouvre) }
  if (d.acces) { acces = d.acces; etape = 1 } if (d.retour) { etape = 2; codeMail = false; image = null } if (d.reprendre) image = null;
  if (d.renvoyer) { await tenter(async () => { const { error } = await sb.auth.resend({ type: "signup", email: adresse, options: await opt({}) }); if (error) throw error; dire("Code renvoyé") }, b); relancerCaptcha(); return }
  dessinerAcces();
});
/* Un code collé arrive souvent avec des guillemets, des espaces, un en-tête ou un caractère invisible : on n'en garde que le code */
const lireCode = (champ, genres) => {
  const m = champ.value.normalize("NFKC").toUpperCase().replace(/[^0-9A-Z]/g, "").match(new RegExp(`(${genres})([0-9A-FOIL]{12})$`));
  if (!m) { champ.focus(); throw { message: `Ce code est incomplet ou mal copié. Attendu : ${genres.slice(0, 3)}- puis trois groupes de quatre caractères.` } }
  const c = m[2].replace(/O/g, "0").replace(/[IL]/g, "1"); return champ.value = `${m[1]}-${c.slice(0, 4)}-${c.slice(4, 8)}-${c.slice(8)}`;
};
const FORMS = {
  connexion: async () => { adresse = $("#c-mail").value.trim(); garder("caserne-rester", $("#c-rester").checked ? "1" : null);
    const { error } = await sb.auth.signInWithPassword({ email: adresse, password: $("#c-mdp").value, options: await opt({}) });
    if (error) { if (error.code === "email_not_confirmed") { acces = "confirmer"; dessinerAcces(); return } throw error } await entrerApres() },
  oubli: async () => { adresse = $("#o-mail").value.trim(); const { error } = await sb.auth.resetPasswordForEmail(adresse, await opt({})); if (error) throw error; acces = "nouveau"; dessinerAcces() },
  nouveau: async () => { const mdp = $("#n-mdp").value; const { error } = await sb.auth.verifyOtp({ email: adresse, token: $("#n-code").value.replace(/\s/g, ""), type: "recovery" }); if (error) throw error;
    const r = await sb.auth.updateUser({ password: mdp }); if (r.error) throw r.error; await sb.auth.signOut({ scope: "others" }); dire("Mot de passe modifié"); await entrerApres() },
  compte: async () => { adresse = $("#i-mail").value.trim(); const code = lireCode($("#i-code"), "CAS|PAR");
    const { error } = await sb.auth.signUp({ email: adresse, password: $("#i-mdp").value, options: await opt({ data: { pseudo: $("#i-pseudo").value.trim(), metier: $("#i-metier").value, code, charte: "oui" } }) });
    if (error) { throw error } acces = "confirmer"; dessinerAcces() },
  confirmer: async () => { const { error } = await sb.auth.verifyOtp({ email: adresse, token: $("#f-code").value.replace(/\s/g, ""), type: "signup" }); if (error) throw error; await entrerApres() },
  methode: async f => { methode = new FormData(f).get("methode"); etape = 3; dessinerAcces() },
  mail: async () => { const { data: s } = await sb.auth.getSession(); const r = await fetch(`${cfg.url}/functions/v1/code-institutionnel`, { method: "POST", headers: { apikey: cfg.cle, Authorization: `Bearer ${s.session?.access_token}`, "Content-Type": "application/json" }, body: JSON.stringify({ adresse: $("#m-mail").value.trim() }) });
    const j = await r.json().catch(() => ({})); if (!r.ok) { dire(j.message || "L’envoi a échoué."); return } codeMail = true; dessinerAcces() },
  "code-mail": async () => { if (!await rpc("confirmer_code", { p_code: $("#m-code").value })) { dire("Code incorrect ou expiré."); return } codeMail = false; await deposee() },
  carte: async () => { const toile = $("#masquage"), blob = await new Promise(r => toile.toBlob(r, "image/jpeg", .85)), chemin = `${compte.id}/${crypto.randomUUID()}`;
    const { error } = await sb.storage.from("justificatifs").upload(chemin, blob, { contentType: "image/jpeg" }); if (error) throw { message: "La photo n’a pas pu être envoyée. Trois envois au maximum." }; await rpc("demander_par_carte", { p_fichier: chemin }); image = null; await deposee() },
  parrain: async () => { await rpc("demander_par_parrainage", { p_code: lireCode($("#p-code"), "PAR") }); await deposee() },
};
const deposee = async () => { etape = 1; await relireCompte(); location.hash = "salons"; router() };
$("#acces").onsubmit = e => { e.preventDefault(); const f = e.target; if (prete) tenter(() => FORMS[f.dataset.f](f), f.querySelector(".btn")).then(() => { if (f.isConnected) relancerCaptcha() }) }; // un jeton consommé ne resservira pas

/* Photo : redessinée dans la page (les métadonnées, dont la position GPS, disparaissent), zones noircies avant l'envoi */
$("#acces").onchange = async e => { if (e.target.id !== "k-fichier" || !e.target.files[0]) return; try { image = await createImageBitmap(e.target.files[0], { imageOrientation: "from-image" }) } catch { return dire("Photo illisible. Essayez un JPEG ou une capture d’écran.") } dessinerAcces() };
const dessinerMasquage = () => { const t = $("#masquage"), k = Math.min(1, 1600 / Math.max(image.width, image.height)), c = t.getContext("2d"); t.width = Math.round(image.width * k); t.height = Math.round(image.height * k); c.drawImage(image, 0, 0, t.width, t.height);
  let a = null, fond = null; const pt = e => { const r = t.getBoundingClientRect(); return [(e.clientX - r.left) * t.width / r.width, (e.clientY - r.top) * t.height / r.height] };
  t.onpointerdown = e => { t.setPointerCapture(e.pointerId); a = pt(e); fond = c.getImageData(0, 0, t.width, t.height) };
  t.onpointermove = e => { if (!a) return; const p = pt(e); c.putImageData(fond, 0, 0); c.fillStyle = "#000"; c.fillRect(Math.min(a[0], p[0]), Math.min(a[1], p[1]), Math.abs(p[0] - a[0]), Math.abs(p[1] - a[1])) };
  t.onpointerup = t.onpointercancel = () => { a = fond = null } };

/* ---------- Compte et session ---------- */
const vider = () => { generation++; minuteurs.forEach(clearInterval); minuteurs = []; canaux.forEach(c => sb.removeChannel(c)); canaux.clear(); salons = []; presents = []; profils.clear(); fil = []; nonLus.clear(); bloques.clear(); dernier = 0; reponseA = null;
  for (const s of ["#fil", "#gens", "#liste-salons", "#tete", "#moi", "#page-admin", "#saisie-info"]) $(s).innerHTML = ""; if (dlg.open) dlg.close() };
const signature = () => JSON.stringify([compte.statut, compte.ouvert, compte.moderateur, compte.verificateur, compte.administrateur, compte.motif, compte.refuse, compte.demande]);
let lecture = null;
const relireCompte = () => lecture ||= (async () => { try {
  const avant = compte && signature();
  const { data, error } = await sb.rpc("mon_compte"); if (error) { if (["PGRST301", "PGRST303"].includes(error.code)) await sortir(true); return }
  if (!data) { if (compte) await sortir(true); return }
  compte = data; const apres = signature();
  if (!canaux.has("compte")) ecouterCompte();
  if (avant !== undefined && avant !== null && avant !== apres) { const c = canaux.get("compte"); canaux.delete("compte"); vider(); if (c) canaux.set("compte", c); router() }
} finally { lecture = null } })();
const ecouterCompte = () => canaux.set("compte", sb.channel("membre:" + compte.id, { config: { private: true } }).on("broadcast", { event: "compte" }, relireCompte).subscribe());
const entrerApres = async () => { compte = null; await relireCompte(); panneau(""); if (membre() && compte.ouvert) { await chargerSalons(); if (ecran === "accueil") { dessinerFacade(true); await new Promise(r => setTimeout(r, matchMedia("(prefers-reduced-motion:reduce)").matches ? 0 : 900)) } } else if (compte?.statut === "en_attente" && !compte.demande) { etape = 2; acces = "invitation"; panneau("invitation"); dessinerAcces(); return } location.hash = "salons"; router() };
const sortir = async (subi = false) => { if (!subi && dedans()) await sb.rpc("quitter"); vider(); compte = null; aal2 = false; await sb.auth.signOut({ scope: "local" }); garder("caserne-rester", null); acces = "connexion"; etape = 1; texte.value = ""; panneau(""); location.hash = "accueil"; router(); dire(subi ? "Votre session est terminée" : "Vous êtes déconnecté") };

/* ---------- Accès fermé ---------- */
const dessinerVerrou = () => { const d = compte?.demande;
  const [t, x, suite, h] = !compte ? ["Cet espace est privé", "Connectez-vous, ou demandez l’accès si vous êtes personnel de santé d’un service d’incendie et de secours.", '<a class="btn" href="#accueil">Aller à la connexion</a>', 100]
    : compte.statut === "en_attente" ? (d ? [d.complement ? "Un complément est nécessaire" : "Inscription en attente de validation", d.complement || "Une personne habilitée examine votre demande. Vous recevrez un e-mail dès sa décision. D’ici là, les salons restent fermés.", `<ol class="suivi"><li class="fait">Compte créé</li><li class="fait">Preuve reçue : ${METHODES[d.methode].toLowerCase()}</li><li>${d.complement ? "Complément attendu de votre part" : "Décision"}</li></ol><div class="btns"><button class="btn2" type="button" data-v="preuve">${d.complement ? "Compléter ma demande" : "Changer de preuve"}</button></div>`, 84] : [compte.refuse ? "Votre demande a été refusée" : "Il reste une étape", compte.refuse ? `Motif : ${compte.motif}` : "Choisissez comment prouver votre appartenance professionnelle.", `<div class="btns"><button class="btn" type="button" data-v="preuve">${compte.refuse ? "Présenter une autre preuve" : "Continuer"}</button></div>`, 92])
    : compte.statut === "suspendu" ? ["Votre accès est suspendu", `Motif : ${compte.motif || "non précisé"}. Fin de la suspension : ${jourHeure(compte.suspendu_jusqu_a)}. Vous ne pouvez ni lire ni écrire d’ici là.`, "", 100]
    : compte.statut === "banni" ? ["Votre accès est fermé", `Votre compte a été banni. Motif : ${compte.motif || "non précisé"}. Pour contester, écrivez à ${cfg.contact}.`, "", 100]
    : ["La Caserne est fermée pour le moment", "Les conversations sont suspendues pour tous. Elles rouvriront dès que possible.", equipe() ? '<div class="btns"><a class="btn2 blien" href="#admin">Administration</a></div>' : "", 100];
  $("#e-verrou").innerHTML = `<div><div class="baie"><span class="volet eteint" data-h="${h}"></span></div><h2>${esc(t)}</h2><p>${esc(x)}</p>${suite}${compte ? `<div class="pied"><a class="lien" href="https://sssm.fr/">Retour à SSSM.FR</a><button type="button" class="lien" data-sortir="1">Se déconnecter</button><button type="button" class="lien" data-effacer="1">Supprimer mon compte</button></div>` : ""}</div>`; hauteurs($("#e-verrou")) };
$("#e-verrou").onclick = e => { if (e.target.closest("[data-v]")) { etape = 2; codeMail = false; image = null; acces = "invitation"; location.hash = "accueil"; router(); panneau("invitation"); dessinerAcces() } };

/* ---------- Salons ---------- */
const chargerSalons = async () => { const g = generation; const [s, b] = await Promise.all([sb.from("salons").select("id,code,nom,sujet,rappel,ordre").order("ordre"), sb.from("blocages").select("bloque")]); if (g !== generation) return; if (s.error) throw s.error;
  salons = s.data; bloques = new Set((b.data || []).map(x => x.bloque)); if (!salons.some(x => x.id === ici)) ici = salons[0]?.id; await chargerGens() };
const chargerGens = async () => { const g = generation; const [p, q] = await Promise.all([sb.from("profils").select("id,pseudo,metier,presence,departement"), sb.rpc("presents")]); if (g !== generation || p.error || q.error) return;
  profils = new Map(p.data.map(x => [x.id, x])); presents = q.data; if (ecran === "salons") { dessinerSalons(); dessinerTete(); dessinerGens() } if (ecran === "accueil") dessinerFacade() };
let attenteGens; const gensBientot = () => { clearTimeout(attenteGens); attenteGens = setTimeout(chargerGens, 300 + Math.random() * 700) };
const CHAMPS = "id,salon_id,auteur_id,texte,reponse_a,cree_le";
const chargerFil = async () => { const g = generation, s = ici; const { data, error } = await sb.from("messages").select(CHAMPS).eq("salon_id", s).order("id", { ascending: false }).limit(50); if (g !== generation || s !== ici) return; if (error) return dire(traduire(error));
  fil = data.reverse(); dernier = fil.at(-1)?.id || 0; finHistorique = data.length < 50; dessinerFil() };
const ancien = async () => { const { data } = await sb.from("messages").select(CHAMPS).eq("salon_id", ici).lt("id", fil[0].id).order("id", { ascending: false }).limit(50); if (!data) return; finHistorique = data.length < 50; const h = zone.scrollHeight; fil = [...data.reverse(), ...fil]; dessinerFil(false); zone.scrollTop = zone.scrollHeight - h };
/* Un signal ne porte qu'un numéro : on lit ensuite tout ce qui manque, sous contrôle de la base */
let rattrapage = null, encore = false;
const rattraper = () => { if (rattrapage) { encore = true; return rattrapage } rattrapage = (async () => { do { encore = false; const g = generation, s = ici;
    const { data, error } = await sb.from("messages").select(CHAMPS).eq("salon_id", s).gt("id", dernier).order("id").limit(100); if (error) { if (error.code === "42501") relireCompte(); break } if (g !== generation || s !== ici) break;
    if (data.some(m => !profils.has(m.auteur_id))) await chargerGens(); for (const m of data) if (m.id > dernier) { fil.push(m); dernier = m.id; dernierSigne = Date.now(); ajouter(m) } if (data.length === 100) encore = true } while (encore) })().finally(() => { rattrapage = null }); return rattrapage };
const ecouterSalons = () => { const g = generation;
  const c = sb.channel("caserne", { config: { private: true } }); c.on("broadcast", { event: "presence" }, gensBientot).on("broadcast", { event: "arret" }, relireCompte).on("broadcast", { event: "salons" }, async () => { generation === g && await reprendre() }).subscribe(); canaux.set("caserne", c);
  for (const s of salons) canaux.set(s.id, sb.channel("salon:" + s.id, { config: { private: true } })
    .on("broadcast", { event: "message" }, async ({ payload }) => { if (g !== generation) return; if (s.id === ici) { if (payload.id < dernier) return chargerFil(); return rattraper() }
      const { data } = await sb.from("messages").select(CHAMPS).eq("id", payload.id).maybeSingle(); if (!data || g !== generation || data.auteur_id === compte.id) return; nonLus.set(s.id, (nonLus.get(s.id) || 0) + 1); if (ecran === "salons") dessinerSalons(); if (data.reponse_a) { const r = await sb.from("messages").select("auteur_id").eq("id", data.reponse_a).maybeSingle(); data.aMoi = r.data?.auteur_id === compte.id } notifier(s, data) })
    .on("broadcast", { event: "retrait" }, ({ payload }) => { if (s.id !== ici) return; fil = fil.filter(m => m.id !== payload.id); dessinerFil(false) })
    .on("broadcast", { event: "saisie" }, ({ payload }) => { if (s.id === ici && payload.qui !== compte?.id && !bloques.has(payload.qui) && profils.has(payload.qui)) montrerSaisie(payload.qui) })
    .subscribe(st => { if (st === "SUBSCRIBED" && s.id === ici && g === generation) rattraper() })) };
const reprendre = async () => { const c = canaux.get("compte"); canaux.delete("compte"); const s = ici; vider(); ici = s; if (c) canaux.set("compte", c); router() };
/* Filet de sécurité : si le temps réel n'a rien transmis, on relit les nouveaux messages toutes les 20 secondes.
   Suspendu si l'onglet est masqué, hors ligne, hors des salons, si l'on est seul dans le salon, ou après 5 minutes sans geste ni message. */
let dernierSigne = Date.now();
const salonActif = () => Date.now() - dernierSigne < 300000 && dans(ici).some(g => g.id !== compte.id);
const filetDeSecurite = () => { if (!document.hidden && navigator.onLine && dedans() && ecran === "salons" && ici && salonActif()) rattraper() };
for (const g of ["pointerdown", "keydown", "wheel", "touchmove"]) addEventListener(g, () => { const reprise = Date.now() - dernierSigne >= 300000; dernierSigne = Date.now(); if (reprise) filetDeSecurite() }, { passive: true });
const battre = () => { if (dedans() && ici) sb.rpc("battre", { p_salon: ici }).then(({ error }) => { if (error?.code === "42501") relireCompte() }) };
let enCours = null;
const ouvrirSalons = async () => { if (enCours) return enCours; if (canaux.has("caserne")) { dessinerTout(); return } return enCours = tenter(async () => { const g = generation; await chargerSalons(); if (g !== generation) return; dessinerTout(); ecouterSalons(); battre(); await chargerFil(); await chargerGens();
    minuteurs.push(setInterval(battre, 45000), setInterval(chargerGens, 60000), setInterval(relireCompte, 60000), setInterval(filetDeSecurite, 20000)) }).finally(() => { enCours = null }) };
document.addEventListener("visibilitychange", () => { if (!document.hidden && dedans() && canaux.has("caserne")) { battre(); rattraper(); relireCompte() } });

const dessinerSalons = () => {
  $("#liste-salons").innerHTML = salons.map(s => { const g = dans(s.id), n = g.length, u = nonLus.get(s.id) || 0;
    return `<button type="button" class="salon${u ? " nonlu" : ""}" data-salon="${s.id}" ${s.id === ici ? 'aria-current="true"' : ""}><span class="mini" aria-hidden="true"><span class="gens-porte">${g.slice(0, 3).map(x => `<span class="gus ${TEINTE[x.metier]}"></span>`).join("")}</span><span class="volet" data-h="${n ? Math.max(8, 38 - n * 4) : 100}"></span></span><span><span class="n">${esc(s.nom)}</span><br><span class="doux">${n ? `<b>${n}</b> ${n > 1 ? "présents" : "présent"}` : "Personne pour l’instant"}</span></span>${u ? `<span class="pastille" aria-label="${u} non lus">${u > 99 ? "99+" : u}</span>` : ""}</button>` }).join(""); hauteurs($("#liste-salons"));
  const moi = profils.get(compte.id) || compte;
  if (document.activeElement?.id !== "mon-statut") $("#moi").innerHTML = `<div class="qui">${avatar(moi)}<span>${esc(moi.pseudo)}${badge}<br><span class="doux">${METIERS[moi.metier]}</span></span></div><div class="deux"><label class="choix-statut ${moi.presence}"><span class="pt"></span><select id="mon-statut" aria-label="Mon statut">${Object.entries(STATUTS).map(([k, v]) => `<option value="${k}" ${k === moi.presence ? "selected" : ""}>${v}</option>`).join("")}</select></label><button type="button" class="btn2" data-compte="1">Mon compte</button></div>${moi.presence === "garde" ? '<p class="doux">Ni lieu, ni horaire, ni équipe affichés.</p>' : ""}<div class="sorties"><a href="https://sssm.fr/">Retour à SSSM.FR</a><button type="button" data-sortir="1">Se déconnecter</button></div>`;
};
$("#moi").onchange = e => { if (e.target.id === "mon-statut") { const v = e.target.value; e.target.blur(); tenter(async () => { await rpc("definir_presence", { p_presence: v }); compte.presence = v; await chargerGens() }) } };
const metier = g => METIERS[g.metier] + (g.departement ? `, département ${esc(g.departement)}` : "");
const dessinerGens = () => { const l = dans(ici), autres = presents.filter(p => p.salon_id !== ici && profils.has(p.id));
  $("#gens").innerHTML = `<h3>${l.length ? `${l.length} dans ce salon` : "Personne dans ce salon"}</h3>` + l.map(g => `<button type="button" class="pers ${TEINTE[g.metier]} ${g.presence}" data-fiche="${g.id}">${avatar(g)}<span><b>${esc(g.pseudo)}${badge}${g.id === compte.id ? " (vous)" : ""}</b><span class="metier">${metier(g)}</span>${g.presence === "dispo" ? "" : `<span class="doux">, ${STATUTS[g.presence].toLowerCase()}</span>`}</span></button>`).join("") + (autres.length ? `<h3>${autres.length} ailleurs dans La Caserne</h3>` + autres.map(p => { const g = profils.get(p.id); return `<button type="button" class="pers loin ${TEINTE[g.metier]}" data-fiche="${g.id}">${avatar(g)}<span><b>${esc(g.pseudo)}${badge}</b><span class="doux">${esc(salons.find(s => s.id === p.salon_id)?.nom)}</span></span></button>` }).join("") : "");
  $("#nb-ici").textContent = l.length };
const dessinerTete = () => { const s = salons.find(x => x.id === ici); if (!s) return; $("#tete").innerHTML = `<div><h2>${esc(s.nom)}</h2><p class="doux">${esc(s.sujet)}</p></div><div class="foule" aria-hidden="true">${dans(ici).slice(0, 6).map(g => avatar(g)).join("")}</div>`; $("#texte").placeholder = innerWidth < 600 ? "Votre message" : `Écrire dans « ${s.nom} »` };
const seulsSmileys = x => /^(\p{Extended_Pictographic}|\uFE0F|\s){1,8}$/u.test(x);
const htmlMsg = (m, i) => { const g = qui(m.auteur_id), av = fil[i - 1], moi = m.auteur_id === compte.id, c = m.reponse_a ? fil.find(x => x.id === m.reponse_a) : null, suite = av && av.auteur_id === m.auteur_id && !m.reponse_a && new Date(m.cree_le) - new Date(av.cree_le) < 300000, connu = profils.has(m.auteur_id);
  return `<div class="msg ${TEINTE[g.metier]}${suite ? " suite" : ""}${moi ? " perso" : ""}" data-id="${m.id}">${avatar(g, "button", `type="button" ${connu ? `data-fiche="${m.auteur_id}"` : ""} aria-label="Profil de ${esc(g.pseudo)}"`)}<div class="ent"><button type="button" class="pseudo" ${connu ? `data-fiche="${m.auteur_id}"` : ""}>${esc(g.pseudo)}</button>${connu ? badge : ""}<span class="doux">${connu ? METIERS[g.metier] : ""}</span><time datetime="${m.cree_le}">${new Date(m.cree_le).toDateString() === new Date().toDateString() ? heure(m.cree_le) : jourHeure(m.cree_le)}</time></div>
    <div class="corps">${m.reponse_a ? (c ? `<button type="button" class="citation" data-vers="${c.id}"><b>${esc(qui(c.auteur_id).pseudo)}</b> ${esc(c.texte)}</button>` : '<span class="citation">Message plus ancien ou indisponible</span>') : ""}<span class="txt${seulsSmileys(m.texte) ? " gros" : ""}">${esc(m.texte).replace(/\n/g, "<br>")}</span></div><div class="actions"><button type="button" data-rep="${m.id}">Répondre</button>${moi ? `<button type="button" data-suppr="${m.id}">Supprimer</button>` : `<button type="button" data-sig="${m.id}">Signaler</button>`}</div></div>` };
const zone = $("#fil"), enBas = () => zone.scrollHeight - zone.scrollTop - zone.clientHeight < 90, descendre = () => { zone.scrollTop = zone.scrollHeight; $("#nouveaux").hidden = true };
const dessinerFil = (bas = true) => { const s = salons.find(x => x.id === ici); if (!s) return; const y = zone.scrollTop;
  zone.innerHTML = (s.rappel ? `<p class="rappel">${esc(s.rappel)}</p>` : "") + (fil.length ? (finHistorique ? `<p class="garde-hist">Les messages s’effacent après ${pluriel(compte.conservation_jours, "jour", "jours")}.</p>` : '<button type="button" class="btn2 plus" data-ancien="1">Messages plus anciens</button>') + fil.map(htmlMsg).join("") : `<div class="vide-salon"><h2>La porte est ouverte</h2><p>Personne n’a parlé ici récemment. Lancez la conversation${s.code === "cafe" ? "." : ", ou passez au café voir qui est là."}</p></div>`); if (bas) descendre(); else zone.scrollTop = y };
const ajouter = m => { const moi = m.auteur_id === compte.id, bas = enBas() || moi; if (fil.length === 1) dessinerFil(); else zone.insertAdjacentHTML("beforeend", htmlMsg(m, fil.length - 1)); if (bas) descendre(); else $("#nouveaux").hidden = false;
  if (saisisseur === m.auteur_id) $("#saisie-info").textContent = ""; if (!moi) { m.aMoi = fil.find(x => x.id === m.reponse_a)?.auteur_id === compte.id; notifier(salons.find(s => s.id === ici), m) } };
$("#nouveaux").onclick = descendre; zone.addEventListener("scroll", () => { if (enBas()) $("#nouveaux").hidden = true });
let saisisseur = null, finSaisie; const montrerSaisie = id => { saisisseur = id; $("#saisie-info").innerHTML = `<i><span></span></i>${esc(qui(id).pseudo)} écrit…`; clearTimeout(finSaisie); finSaisie = setTimeout(() => { saisisseur = null; $("#saisie-info").textContent = "" }, 5000) };
const vue = v => { $("#e-salons").dataset.vue = v; $$(".barre button").forEach(b => b.toggleAttribute("aria-current", b.dataset.vue === v)); if (v === "chat") descendre() };
$(".barre").onclick = e => { const b = e.target.closest("[data-vue]"); if (b) vue(b.dataset.vue) };
const dessinerTout = () => { dessinerSalons(); dessinerTete(); dessinerGens(); dessinerFil() };
const entrer = async id => { ici = id; nonLus.delete(id); fil = []; dernier = 0; finHistorique = true; annulerReponse(); $("#saisie-info").textContent = ""; dessinerTout(); vue("chat"); battre(); await chargerFil(); gensBientot() };

const annulerReponse = () => { reponseA = null; $("#cite").hidden = true };
const texte = $("#texte"), ajuster = () => { texte.style.height = "auto"; texte.style.height = texte.scrollHeight + "px" };
let envoi = false;
const envoyer = async () => { const x = texte.value.trim(); if (!x || envoi) return; envoi = true; const r = reponseA; texte.value = ""; ajuster(); annulerReponse(); $("#smileys").hidden = true;
  if (await tenter(() => rpc("envoyer_message", { p_salon: ici, p_texte: x, p_reponse_a: r }))) await rattraper(); else if (!texte.value && dedans()) { texte.value = x; ajuster() } envoi = false };
$("#composer").onsubmit = e => { e.preventDefault(); envoyer(); texte.focus() };
let derniereSaisie = 0; texte.oninput = () => { ajuster(); if (texte.value && Date.now() - derniereSaisie > 4000 && dedans()) { derniereSaisie = Date.now(); sb.rpc("je_tape", { p_salon: ici }).then(() => {}) } };
texte.onkeydown = e => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); envoyer() } if (e.key === "Escape") annulerReponse() };
$("#smileys").innerHTML = SMILEYS.map(s => `<button type="button" aria-label="${s}">${s}</button>`).join("");
$("#b-smiley").onclick = () => { const p = $("#smileys"); p.hidden = !p.hidden; $("#b-smiley").setAttribute("aria-expanded", !p.hidden) };
$("#smileys").onclick = e => { const b = e.target.closest("button"); if (b) { texte.setRangeText(b.textContent, texte.selectionStart, texte.selectionEnd, "end"); texte.focus(); ajuster() } };
/* Clavier virtuel */
let plein = 0, largeur = 0;
const vv = window.visualViewport, caler = () => { if (!vv) return; if (vv.width !== largeur) { largeur = vv.width; plein = 0 } plein = Math.max(plein, vv.height);
  document.body.classList.toggle("clavier", document.activeElement === texte && vv.height < plein * .8); // Android peut fermer le clavier sans quitter le champ
  const bas = enBas(), st = document.documentElement.style; st.setProperty("--haut", Math.round(vv.height) + "px"); st.setProperty("--dec", Math.round(vv.offsetTop) + "px"); if (bas) descendre() };
vv?.addEventListener("resize", caler); vv?.addEventListener("scroll", caler);
texte.onfocus = texte.onblur = caler; caler();
$("#composer").addEventListener("pointerdown", e => { if (e.target.closest("button") && document.activeElement === texte) e.preventDefault() });

/* ---------- Mon compte, notifications, fiches ---------- */
const NOTIFS = { reponse: "Quand on me répond", salon: "À chaque message du salon ouvert", garde: "Silence total quand je suis « De garde »" }, notifs = { reponse: false, salon: false, garde: true };
try { Object.assign(notifs, JSON.parse(lire("caserne-notifs") || "{}")) } catch {}
const notifier = (s, m) => { if (!s || (notifs.garde && compte.presence === "garde")) return; const vu = s.id === ici && ecran === "salons" && $("#e-salons").dataset.vue === "chat" && !document.hidden && enBas(); if (vu) return;
  const t = notifs.reponse && m.aMoi ? `On vous a répondu dans « ${s.nom} »` : notifs.salon && s.id === ici ? `Nouveau message dans « ${s.nom} »` : ""; if (!t) return;
  if (document.hidden && window.Notification?.permission === "granted") { try { new Notification("La Caserne", { body: t, silent: true, tag: "caserne" }) } catch {} } else dire(t) };
const monCompte = () => ouvrir(`<h2>Mon compte</h2><h3>Notifications</h3><p class="doux">Désactivées par défaut. Sans son, et jamais le texte du message.</p>${Object.entries(NOTIFS).map(([k, t]) => `<div class="rang"><span class="g">${t}</span><button type="button" class="inter" role="switch" aria-checked="${notifs[k]}" aria-label="${t}" data-notif="${k}"></button></div>`).join("")}
  <h3>Département</h3><form id="f-dep" class="ajout"><input id="d-num" value="${esc(compte.departement)}" maxlength="3" placeholder="57" aria-label="Numéro du département"><button class="btn2">Enregistrer</button><label class="coche"><input type="checkbox" id="d-voir" ${compte.departement_visible ? "checked" : ""}>L’afficher aux membres, sauf quand je suis « De garde »</label></form>
  <div class="btns"><button type="button" class="btn2" data-theme="1">Mode clair ou sombre</button><button type="button" class="btn2" data-parrainer="1">Parrainer un collègue</button>${equipe() ? '<a class="btn2 blien" href="#admin" data-fermer>Administration</a>' : ""}<button type="button" class="btn2" data-effacer="1">Supprimer mon compte</button><button type="button" class="btn2" data-fermer>Fermer</button></div>`);
dlg.addEventListener("submit", e => { e.preventDefault(); if (e.target.id === "f-dep") tenter(async () => { const d = $("#d-num").value.trim().toUpperCase(), v = $("#d-voir").checked; if (d && !/^(0[1-9]|[1-8]\d|9[0-5]|2A|2B|97[1-6])$/.test(d)) throw { message: "Numéro de département invalide" }; await rpc("definir_departement", { p_departement: d, p_visible: v }); compte.departement = d; compte.departement_visible = v && !!d; dire("Département enregistré"); chargerGens() }) });
const fiche = id => { const g = profils.get(id); if (!g) return; ouvrir(`<div class="fiche ${TEINTE[g.metier]}">${avatar(g)}<div><h2>${esc(g.pseudo)}${badge}</h2><p>${metier(g)}</p></div></div><p class="doux">${STATUTS[g.presence]}. Son appartenance professionnelle a été vérifiée.</p><div class="btns">${id === compte.id ? "" : `<button class="btn2" type="button" data-bloquer="${id}">${bloques.has(id) ? "Débloquer" : "Bloquer"}</button>`}<button class="btn2" type="button" data-fermer>Fermer</button></div>`) };
const choisir = (titre, intro, options, bouton, f) => { ouvrir(`<form id="f-choix"><h2>${titre}</h2>${intro}${options}<div class="btns"><button class="btn">${bouton}</button><button class="btn2" type="button" data-fermer>Annuler</button></div></form>`); $("#f-choix").onsubmit = e => { e.preventDefault(); const d = new FormData(e.target); tenter(async () => { await f(d); if (dlg.open && $("#f-choix")) dlg.close() }, e.target.querySelector(".btn")) } };
document.addEventListener("click", e => {
  const b = e.target.closest("[data-fiche],[data-bloquer],[data-sig],[data-rep],[data-suppr],[data-vers],[data-compte],[data-sortir],[data-effacer],[data-parrainer],[data-notif],[data-theme],[data-ancien],[data-annule],#liste-salons [data-salon]");
  if (!b) { const m = e.target.closest(".msg"); if (m) { const o = m.classList.contains("ouvert"); $$(".msg.ouvert").forEach(x => x.classList.remove("ouvert")); m.classList.toggle("ouvert", !o) } return } const d = b.dataset;
  if (b === document.documentElement) return;
  if (d.fiche) fiche(d.fiche); else if (d.compte) monCompte(); else if (d.sortir) sortir(); else if (d.theme && b.tagName === "BUTTON") changerTheme(); else if (d.annule) annulerReponse(); else if (d.ancien) tenter(ancien, b);
  else if (d.salon) entrer(d.salon); else if (d.vers) zone.querySelector(`[data-id="${d.vers}"]`)?.scrollIntoView({ block: "center" });
  else if (d.rep) { const m = fil.find(x => x.id === +d.rep); if (!m) return; reponseA = m.id; $("#cite").innerHTML = `<span>Réponse à <b>${esc(qui(m.auteur_id).pseudo)}</b> : ${esc(m.texte)}</span><button type="button" class="lien" data-annule="1">Annuler</button>`; $("#cite").hidden = false; texte.focus() }
  else if (d.suppr) tenter(async () => { await rpc("supprimer_message", { p_id: +d.suppr }); fil = fil.filter(m => m.id !== +d.suppr); dessinerFil(false) }, b);
  else if (d.sig) { const m = fil.find(x => x.id === +d.sig); if (m) choisir("Signaler ce message", `<p class="extrait">${esc(m.texte)}</p>`, Object.entries(MOTIFS).map(([k, t], i) => `<label class="coche"><input type="radio" name="motif" value="${k}" ${i ? "" : "checked"}>${t}</label>`).join(""), "Envoyer aux modérateurs", async f => { await rpc("signaler", { p_message: m.id, p_motif: f.get("motif") }); dire("Signalement envoyé aux modérateurs") }) }
  else if (d.bloquer) tenter(async () => { const q = bloques.has(d.bloquer) ? await sb.from("blocages").delete().eq("bloque", d.bloquer) : await sb.from("blocages").insert({ bloque: d.bloquer }); if (q.error) throw q.error; dlg.close(); await chargerSalons(); await chargerFil() }, b);
  else if (d.notif) { notifs[d.notif] = !notifs[d.notif]; b.setAttribute("aria-checked", notifs[d.notif]); garder("caserne-notifs", JSON.stringify(notifs)); if (notifs[d.notif] && d.notif !== "garde" && window.Notification?.permission === "default") Notification.requestPermission().catch(() => {}) }
  else if (d.parrainer) choisir("Parrainer un collègue", "<p>Votre parrainage ouvre une demande. Une autre personne prend la décision finale.</p>", '<label class="coche"><input type="checkbox" required>Je connais personnellement cette personne, et j’atteste qu’elle est personnel de santé d’un service d’incendie et de secours.</label>', "Créer le code", async () => montrerCode("Code de parrainage", await rpc("creer_parrainage", { p_atteste: true }), "Il sert une seule fois et expire après 7 jours."));
  else if (d.effacer) choisir("Supprimer mon compte ?", "<p>Votre profil, vos messages et votre demande seront effacés. C’est définitif.</p><p class=\"aide\">Pour la sécurité de tous, les signalements, les preuves liées à un incident et les traces de connexion restent gardés pour une durée limitée, sous accès restreint.</p>", '<label class="coche"><input type="checkbox" required>Je veux supprimer mon compte.</label>', "Supprimer", async () => { await rpc("supprimer_mon_compte"); await sortir(true); dire("Votre compte est supprimé") });
});
const montrerCode = (t, code, x) => ouvrir(`<h2>${t}</h2><p class="extrait"><code>${esc(code)}</code></p><p>${x} Notez-le maintenant, il ne sera plus affiché.</p><div class="btns"><button class="btn2" type="button" data-fermer>Fermer</button></div>`);

/* ---------- Administration ---------- */
const RUBRIQUES = { apercu: ["Vue d’ensemble", equipe], demandes: ["Demandes d’inscription", () => compte.verificateur], signalements: ["Signalements", () => compte.moderateur], preuves: ["Preuves", () => compte.administrateur], membres: ["Membres", () => compte.moderateur], statistiques: ["Statistiques", () => compte.administrateur], domaines: ["Domaines approuvés", () => compte.administrateur], invitations: ["Invitations", () => compte.administrateur], salons: ["Salons", () => compte.administrateur], reglages: ["Réglages", () => compte.administrateur] };
let apercu = {}, tour = 0; const page = $("#page-admin");
const doubleAuth = async () => { const { data } = await sb.auth.mfa.getAuthenticatorAssuranceLevel(); aal2 = data?.currentLevel === "aal2"; if (aal2) return true; const f = (await sb.auth.mfa.listFactors()).data, sur = f?.totp?.find(x => x.status === "verified"); let id = sur?.id, qr = "";
  if (!id) { for (const x of f?.all?.filter(x => x.status !== "verified") || []) await sb.auth.mfa.unenroll({ factorId: x.id }); const { data: n, error } = await sb.auth.mfa.enroll({ factorType: "totp", friendlyName: "La Caserne", issuer: "La Caserne" }); if (error) throw error; id = n.id; qr = `<p>Première fois : scannez ce code avec une application d’authentification.</p><img class="qr" alt="Code à scanner" src="${esc(n.totp.qr_code)}"><p class="doux">Ou saisissez la clé : <code>${esc(n.totp.secret)}</code></p>` }
  page.innerHTML = `<h2>Double authentification</h2><p>Elle est obligatoire pour l’équipe.</p>${qr}<form id="f-mfa" class="ajout"><label for="a-code">Code à 6 chiffres</label><input id="a-code" inputmode="numeric" autocomplete="one-time-code" maxlength="6" required><button class="btn">Vérifier</button></form>`;
  $("#f-mfa").onsubmit = e => { e.preventDefault(); e.stopPropagation(); tenter(async () => { const { error } = await sb.auth.mfa.challengeAndVerify({ factorId: id, code: $("#a-code").value }); if (error) throw { message: "Code incorrect, réessayez" }; aal2 = true; dessinerAdmin() }, e.target.querySelector(".btn")) }; return false };
const menuAdmin = () => { $("#menu-admin").innerHTML = Object.entries(RUBRIQUES).filter(([, r]) => r[1]()).map(([k, r]) => `<button type="button" data-r="${k}" ${k === rubrique ? 'aria-current="page"' : ""}>${r[0]}${["demandes", "signalements"].includes(k) && apercu[k] ? `<span class="pastille">${apercu[k]}</span>` : ""}</button>`).join("") + '<a class="menu-lien" href="#salons">Revenir aux salons</a>' };
const dessinerAdmin = async () => { const t = ++tour; if (!equipe()) { $("#menu-admin").innerHTML = ""; page.innerHTML = '<h2>Accès réservé</h2><p>L’administration est ouverte à l’équipe de La Caserne.</p><p><a class="lien" href="#salons">Revenir à La Caserne</a></p>'; return }
  if (!RUBRIQUES[rubrique][1]()) rubrique = "apercu"; menuAdmin();
  await tenter(async () => { if (!aal2 && !await doubleAuth()) return; const [a, html] = await Promise.all([rpc("apercu"), PAGES[rubrique]()]); if (t !== tour || ecran !== "admin") return; apercu = a; menuAdmin(); page.innerHTML = html; hauteurs(page); largeurs(page) }) };
const rangs = (l, f, vide) => l.length ? l.map(f).join("") : `<h3>${vide}</h3>`;
const chiffre = (n, t) => `<div><b>${n ?? "–"}</b>${t}</div>`;
const barres = (l, classe, legende) => { const max = Math.max(1, ...l.map(x => x.n)); return `<div class="barres ${classe}" role="img" aria-label="${legende}, maximum ${max}">${l.map((x, i) => `<div class="${x.n === max ? "pic" : ""}" title="${esc(x.t)} : ${x.n}">${x.n === max && l.findIndex(y => y.n === max) === i ? `<em>${x.n}</em>` : ""}<i data-h="${x.n / max * 78}"></i><span>${x.l || ""}</span></div>`).join("")}</div>` };
const PAGES = {
  apercu: async () => { const [a, j] = await Promise.all([rpc("apercu"), rpc("lister_journal")]); return `<h2>Vue d’ensemble</h2>${a.ouvert ? "" : '<p class="erreur">La Caserne est fermée : personne ne lit ni n’écrit.</p>'}<div class="chiffres">${chiffre(a.presents, "connectés maintenant")}${chiffre(a.membres, `membres vérifiés sur ${a.capacite}`)}${"demandes" in a ? chiffre(a.demandes, "demandes à examiner") : ""}${"signalements" in a ? chiffre(a.signalements, "signalements à traiter") : ""}</div><h3>Journal</h3>${rangs(j.slice(0, 40), x => `<div class="rang"><span class="doux">${jourHeure(x.le)}</span><span class="g">${esc(x.acteur || "Système")} : ${esc(x.action)}${x.cible ? `, ${esc(x.cible)}` : ""}${x.detail ? ` <span class="doux">(${esc(x.detail)})</span>` : ""}</span></div>`, "Rien à signaler")}` },
  demandes: async () => { const l = await rpc("lister_demandes"); return `<h2>Demandes d’inscription</h2><p class="doux">Le candidat reçoit un e-mail à chaque décision. Une preuve disparaît dès la décision.</p>${rangs(l, d => `<div class="rang ${TEINTE[d.metier]}">${avatar({ ...d, presence: "absent" })}<div class="g"><b>${esc(d.pseudo)}</b> <span class="doux">${METIERS[d.metier]}, ${jourHeure(d.cree_le)}</span><br><span class="etat">${METHODES[d.methode]}</span><br><span class="doux">${d.methode === "mail" ? `Code confirmé sur ${esc(d.domaine)}. ${d.nominatif ? "Adresse de forme nominative." : "<b>Adresse non nominative : à vérifier.</b>"}` : d.methode === "parrain" ? `Parrainé par ${esc(d.parrain || "un ancien membre")}.` : "Photo de carte à contrôler."}</span>${d.complement ? `<br><span class="etat mal">Complément demandé : ${esc(d.complement)}</span>` : ""}</div><div class="btns">${d.peut_decider ? `<button class="btn" type="button" data-a="${d.methode === "carte" ? "carte" : "valider"}" data-id="${d.user_id}" data-nom="${esc(d.pseudo)}">${d.methode === "carte" ? "Contrôler la carte" : "Valider"}</button><button class="btn2" type="button" data-a="refuser" data-id="${d.user_id}" data-nom="${esc(d.pseudo)}">Refuser</button>` : `<span class="doux">${d.methode === "carte" ? "Réservé aux personnes habilitées" : "Vous êtes son parrain"}</span>`}<button class="btn2" type="button" data-a="complement" data-id="${d.user_id}" data-nom="${esc(d.pseudo)}">Demander un complément</button></div></div>`, "Aucune demande en attente")}` },
  signalements: async () => { const l = await rpc("lister_signalements"); return `<h2>Signalements</h2><p class="doux">Patient identifiable et information opérationnelle : le message est déjà masqué.</p>${rangs(l, s => `<div class="rang"><div class="g"><b>${esc(s.auteur || "Ancien membre")}</b> <span class="doux">dans ${esc(s.salon)}. ${ecrit(s.message_le)}. Signalé le ${dateHeure(s.cree_le)}</span><p class="extrait">${esc(s.texte)}</p><span class="etat mal">${MOTIFS[s.motif]}</span> <span class="doux">signalé par ${esc(s.par || "un ancien membre")}</span></div><div class="btns"><button class="btn" type="button" data-a="retirer" data-id="${s.id}">Supprimer le message</button><button class="btn2" type="button" data-a="classer" data-id="${s.id}">Classer sans suite</button>${s.auteur_id ? `<button class="btn2" type="button" data-a="suspendre" data-id="${s.auteur_id}" data-nom="${esc(s.auteur)}">Suspendre</button>` : ""}${compte.administrateur ? `<button class="btn2" type="button" data-a="preserver" data-id="${s.id}">Préserver la preuve</button>` : ""}</div></div>`, "Tout est traité")}` },
  preuves: async () => { const l = await rpc("lister_preuves"), nu = Date.now(); return `<h2>Preuves</h2><p class="doux">Copies gardées pour une enquête, à partir d’un signalement. Chaque lecture est inscrite au journal. À l’échéance, tout est effacé, sauf préservation en cours.</p>${rangs(l, p => { const echu = new Date(p.expire_le) <= nu, tot = new Date(p.reexamen_des) > nu; return `<div class="rang"><div class="g"><b>Dossier ${p.id}</b> <span class="doux">${FINALITES[p.finalite]}, ${pluriel(p.pieces, "message", "messages")} dans ${esc(p.salon)}</span><br>${esc(p.motif)}<br><span class="doux">Ouvert par ${esc(p.ouvert_par)} le ${dateHeure(p.ouvert_le)}.</span>${p.judiciaire ? `<br><span class="etat mal">Préservation judiciaire active : ${esc(p.judiciaire)}</span>` : ""}<br>${echu ? `<span class="etat mal">Échéance dépassée depuis le ${jourAn(p.expire_le)} : à réexaminer</span>` : `<span class="doux">Échéance le ${jourAn(p.expire_le)}.${tot ? ` Réexamen possible à partir du ${jourAn(p.reexamen_des)}.` : ""}</span>`}${p.obstacle ? `<br><span class="doux">${esc(p.obstacle)} : effacement impossible.</span>` : ""}</div><div class="btns">${echu ? "" : `<button class="btn" type="button" data-a="consulter" data-id="${p.id}">Consulter</button>`}${tot ? "" : `<button class="btn2" type="button" data-a="prolonger" data-id="${p.id}">Réexaminer</button>`}${+p.reexamens ? `<button class="btn2" type="button" data-a="historique" data-id="${p.id}">${pluriel(+p.reexamens, "réexamen", "réexamens")}</button>` : ""}${p.judiciaire ? `<button class="btn2" type="button" data-a="lever" data-id="${p.id}">Lever la préservation</button>` : `<button class="btn2" type="button" data-a="geler" data-id="${p.id}">Préservation judiciaire</button>`}${p.obstacle ? "" : `<button class="btn2" type="button" data-a="clore" data-id="${p.id}">Clore et effacer</button>`}</div></div>` }, "Aucun dossier")}` },
  membres: async () => { const l = await rpc("lister_membres"), E = { en_attente: "En attente", verifie: "Vérifié", suspendu: "Suspendu", banni: "Banni" }; return `<h2>Membres</h2><p class="doux">Ni nom réel, ni e-mail, ni justificatif n’apparaissent ici.</p>${l.map(m => { const moi = m.id === compte.id; return `<div class="rang ${TEINTE[m.metier]}">${avatar({ ...m, presence: "absent" })}<div class="g"><b>${esc(m.pseudo)}${m.statut === "verifie" ? badge : ""}</b><br><span class="doux">${METIERS[m.metier]}${m.motif ? `. ${esc(m.motif)}` : ""}${m.statut === "suspendu" ? `, jusqu’au ${jourHeure(m.suspendu_jusqu_a)}` : ""}</span>${compte.administrateur && m.statut === "verifie" && !moi ? `<div class="droits">${[["moderateur", "Modération"], ["verificateur", "Vérification"], ["administrateur", "Administration"], ["habilite", "Voir les cartes"]].map(([k, t]) => `<label><input type="checkbox" data-droit="${k}" data-id="${m.id}" ${m[k] ? "checked" : ""}>${t}</label>`).join("")}</div>` : ""}</div><span class="etat ${m.statut === "verifie" ? "bien" : m.statut === "en_attente" ? "" : "mal"}">${E[m.statut]}</span>${moi ? '<span class="doux">Vous</span>' : `<div class="btns">${m.statut === "verifie" && !m.administrateur ? `<button class="btn2" type="button" data-a="suspendre" data-id="${m.id}" data-nom="${esc(m.pseudo)}">Suspendre</button>` : ""}${m.statut === "suspendu" || (m.statut === "banni" && compte.administrateur) ? `<button class="btn2" type="button" data-a="retablir" data-id="${m.id}">Rétablir</button>` : ""}${compte.administrateur && m.statut !== "banni" && !m.administrateur ? `<button class="btn2" type="button" data-a="bannir" data-id="${m.id}" data-nom="${esc(m.pseudo)}">Bannir</button>` : ""}</div>`}</div>` }).join("")}` },
  statistiques: async () => { const s = await rpc("statistiques", { p_jours: 30 }), j = s.jours, d = j.at(-1) || {}, pct = (a, b) => b ? Math.round(100 * a / b) + " %" : "–", tot = k => j.reduce((n, x) => n + x[k], 0), court = x => x.jour.slice(8) + "/" + x.jour.slice(5, 7);
    const q = x => { const p = Math.min(100, 100 * x.valeur / x.maximum); return `<div class="quota"><span>${esc(x.nom)}</span><b>${Number(x.valeur).toLocaleString("fr-FR")} / ${x.maximum.toLocaleString("fr-FR")}</b><div class="jauge${p >= 80 ? " haut" : ""}"><i data-l="${p}"></i></div></div>` };
    return `<h2>Statistiques</h2><p class="doux">Totaux seulement. Aucun suivi individuel n’est affiché ni conservé au-delà de 61 jours.</p><div class="chiffres">${chiffre(s.inscrits, "comptes")}${chiffre(s.verifies, "membres vérifiés")}${chiffre(d.actifs_jour, "actifs aujourd’hui")}${chiffre(d.actifs_7j, "actifs sur 7 jours")}${chiffre(d.actifs_30j, "actifs sur 30 jours")}${chiffre(Math.max(0, ...j.map(x => x.pic)), "pic simultané, 30 jours")}</div>
    <h3>Fidélisation</h3><div class="chiffres">${chiffre(pct(d.revenus_7j, d.base_7j), "des actifs de la semaine précédente sont revenus")}${chiffre(pct(d.revenus_30j, d.base_30j), "des actifs du mois précédent sont revenus")}</div>
    <h3>Membres actifs par jour</h3>${j.length ? barres(j.map((x, i) => ({ n: x.actifs_jour, t: court(x), l: i % 7 ? "" : court(x) })), "jours", "Membres actifs par jour") : "<p>Pas encore de données.</p>"}<p class="doux">Sur la période : ${pluriel(tot("inscriptions"), "inscription", "inscriptions")}, ${pluriel(tot("acceptees"), "acceptée", "acceptées")}, ${pluriel(tot("refusees"), "refusée", "refusées")}, ${pluriel(tot("departs"), "départ", "départs")}, ${pluriel(tot("messages"), "message", "messages")}.</p>
    <h3>Fréquentation des salons</h3>${rangs(s.salons, x => `<div class="rang"><b class="g">${esc(x.nom)}</b><span class="doux">${String(x.visiteurs_par_jour).replace(".", ",")} ${x.visiteurs_par_jour >= 2 ? "visiteurs" : "visiteur"} par jour, ${pluriel(x.messages, "message", "messages")}, pic de ${x.pic}</span></div>`, "Pas encore de données")}
    <h3>Professions</h3>${rangs(Object.entries(s.metiers), ([k, n]) => `<div class="rang"><span class="g">${METIERS[k]}</span><b>${n}</b></div>`, "Pas encore de données")}
    <h3>Quotas gratuits</h3>${s.quotas.map(q).join("")}<p class="doux">Le trafic sortant et les appels de fonctions se lisent dans Supabase, rubrique Usage.</p>
    <h3>Dossier partenaires</h3><p>Totaux arrondis à 5 près, petits effectifs retirés. Aucune donnée personnelle, aucun message.</p><p class="btns"><button class="btn2" type="button" data-a="dossier">Télécharger le tableau (CSV)</button></p>` },
  domaines: async () => { const l = await rpc("lister_domaines"); return `<h2>Domaines approuvés</h2><p class="doux">Correspondance exacte, sans sous-domaine. N’ajoutez qu’un domaine vérifié sur le site officiel du service.</p><form id="f-dom" class="ajout"><label for="d-nom">Ajouter un domaine</label><input id="d-nom" autocomplete="off" autocapitalize="off" spellcheck="false" required><button class="btn">Approuver</button></form>${rangs(l, d => `<div class="rang"><div class="g"><code>${esc(d.domaine)}</code></div><button class="btn2" type="button" data-a="retirer-domaine" data-id="${esc(d.domaine)}">Retirer</button></div>`, "Aucun domaine approuvé")}` },
  invitations: async () => { const l = await rpc("lister_invitations"), E = { revoquee: "Révoquée", utilisee: "Utilisée", expiree: "Expirée", en_attente: "En attente" }; return `<h2>Invitations</h2><p class="doux">Un code permet de déposer une demande, pas d’entrer dans les salons. Usage unique, 14 jours.</p><p class="btns"><button class="btn" type="button" data-a="inviter">Créer une invitation</button></p>${rangs(l, v => `<div class="rang"><div class="g">${v.genre === "parrainage" ? "Parrainage" : "Invitation"} du ${jourHeure(v.cree_le)}<br><span class="doux">Expire le ${jourHeure(v.expire_le)}</span></div><span class="etat ${v.etat === "utilisee" ? "bien" : ""}">${E[v.etat]}</span>${v.etat === "en_attente" ? `<button class="btn2" type="button" data-a="revoquer" data-id="${v.id}">Révoquer</button>` : ""}</div>`, "Aucune invitation")}` },
  salons: async () => { const l = await rpc("lister_salons"); return `<h2>Salons</h2><p class="doux">Un salon fermé disparaît pour tous. Ses messages suivent la durée de conservation.</p>${l.map(s => `<div class="rang"><button type="button" class="inter" role="switch" aria-checked="${s.etat === "ouvert"}" aria-label="${esc(s.nom)}" data-a="salon" data-id="${s.id}" ${s.code === "cafe" ? "disabled" : ""}></button><div class="g"><b>${esc(s.nom)}</b><br><span class="doux">${s.code === "cafe" ? "Salon d’arrivée, toujours ouvert" : s.etat === "ouvert" ? "Ouvert" : "Fermé"}</span></div></div>`).join("")}` },
  reglages: async () => { const r = await rpc("lire_reglages"), c = (k, t, x, l) => `<div class="reglage"><label for="r-${k}">${t}<br><small>${x}</small></label><select id="r-${k}" data-reglage="${k}">${[...new Set([...l, r[k]])].sort((a, b) => a - b).map(v => `<option ${v === r[k] ? "selected" : ""}>${v}</option>`).join("")}</select></div>`;
    return `<h2>Réglages</h2><div class="rang"><button type="button" class="inter" role="switch" aria-checked="${r.ouvert}" aria-label="La Caserne est ouverte" data-a="ouvert"></button><div class="g"><b>La Caserne est ${r.ouvert ? "ouverte" : "fermée"}</b><br><span class="doux">Arrêt d’urgence : coupe les conversations pour tous, équipe comprise. L’administration reste accessible.</span></div></div><div class="rang"><button type="button" class="inter" role="switch" aria-checked="${r.inscriptions_ouvertes}" aria-label="Inscriptions" data-a="inscriptions"></button><div class="g"><b>Inscriptions ${r.inscriptions_ouvertes ? "ouvertes" : "fermées"}</b><br><span class="doux">Toujours sur invitation.</span></div></div>
    ${c("conservation_jours", "Conservation des messages, en jours", "Au-delà, ils sont effacés définitivement.", [1, 3, 7, 14, 30])}${c("capacite", "Nombre maximal de comptes", "La bêta vise 15 à 30 personnes.", [30, 50, 100])}${c("messages_par_minute", "Messages par minute et par personne", "Freine le spam.", [5, 10, 20])}` },
};
$("#menu-admin").onclick = e => { const b = e.target.closest("[data-r]"); if (b) { rubrique = b.dataset.r; page.scrollTop = 0; dessinerAdmin().then(() => $("#menu-admin [aria-current]")?.scrollIntoView({ block: "nearest", inline: "center" })) } };
const controlerCarte = async (id, nom) => { const chemin = await rpc("ouvrir_justificatif", { p_user: id }), { data, error } = await sb.storage.from("justificatifs").download(chemin); if (error) throw { message: "La photo n’a pas pu être ouverte" }; const u = URL.createObjectURL(data);
  ouvrir(`<form id="f-carte"><h2>Contrôler la carte de ${esc(nom)}</h2><img class="piece" alt="Carte professionnelle" src="${u}">${["La photo et le nom sont lisibles", "La profession est une profession de santé", "Le service est identifié", "La carte paraît authentique et valide"].map(t => `<label class="coche"><input type="checkbox" required>${t}</label>`).join("")}<p class="aide">Cette consultation est inscrite au journal. N’enregistrez pas l’image.</p><div class="btns"><button class="btn">Valider</button><button class="btn2" type="button" data-fermer>Fermer</button></div></form>`, () => URL.revokeObjectURL(u));
  $("#f-carte").onsubmit = e => { e.preventDefault(); tenter(async () => { await rpc("decider_demande", { p_user: id, p_accepter: true }); dlg.close(); dire(`Accès validé pour ${nom}`); dessinerAdmin() }, e.target.querySelector(".btn")) } };
const jourAn = d => new Date(d).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" }), dateHeure = d => `${jourAn(d)} à ${new Date(d).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" })}`;
// La date d’un message n’est affichée que si elle est certaine. Celle du signalement ne la remplace jamais.
const ecrit = d => d ? `Écrit le ${dateHeure(d)}` : '<b>Date d’écriture inconnue</b>';
const SITUATIONS = { enquete: "Enquête interne en cours", autorite: "Demande d’une autorité en attente", procedure: "Procédure engagée", protection: "Protection d’une personne" };
const FINALITES = { patient: "Patient identifiable", operationnel: "Information opérationnelle", propos: "Propos déplacés", securite: "Sécurité des comptes", judiciaire: "Demande d’une autorité" };
const DUREES = '<label>Durée<select name="j"><option value="30">30 jours</option><option value="90" selected>90 jours</option><option value="180">180 jours</option></select></label>';
const champ = (n, t, l = 300) => `<label>${t}<textarea name="${n}" required maxlength="${l}"></textarea></label>`;
const ACTIONS = {
  valider: (id, n) => choisir(`Valider ${esc(n)} ?`, "<p>Cette personne entrera aussitôt dans les salons.</p>", '<label class="coche"><input type="checkbox" required>Je confirme qu’il s’agit d’un personnel de santé d’un service d’incendie et de secours.</label>', "Valider", async () => { await rpc("decider_demande", { p_user: id, p_accepter: true }); dire(`Accès validé pour ${n}`); dessinerAdmin() }),
  carte: controlerCarte,
  refuser: (id, n) => choisir(`Refuser ${esc(n)} ?`, "<p>Le motif lui sera envoyé par e-mail. Restez factuel.</p>", champ("motif", "Motif"), "Refuser", async f => { await rpc("decider_demande", { p_user: id, p_accepter: false, p_motif: f.get("motif") }); dessinerAdmin() }),
  complement: (id, n) => choisir(`Demander un complément à ${esc(n)}`, "<p>Ce texte lui sera envoyé par e-mail.</p>", champ("texte", "Complément attendu"), "Envoyer", async f => { await rpc("demander_complement", { p_user: id, p_texte: f.get("texte") }); dessinerAdmin() }),
  suspendre: (id, n) => choisir(`Suspendre ${esc(n)} ?`, "", `<label>Durée<select name="h"><option value="24">24 heures</option><option value="72">3 jours</option><option value="168">7 jours</option><option value="720">30 jours</option></select></label>${champ("motif", "Motif, visible par la personne")}`, "Suspendre", async f => { await rpc("suspendre_membre", { p_user: id, p_heures: +f.get("h"), p_motif: f.get("motif") }); dessinerAdmin() }),
  bannir: (id, n) => choisir(`Bannir ${esc(n)} ?`, "<p>La lecture est coupée immédiatement, et son adresse institutionnelle ne pourra plus servir.</p>", champ("motif", "Motif, visible par la personne"), "Bannir", async f => { await rpc("bannir_membre", { p_user: id, p_motif: f.get("motif") }); dessinerAdmin() }),
  preserver: id => choisir("Préserver cette preuve ?", "<p>Une copie du message signalé sera gardée au-delà de l’effacement normal. Limitez-vous au nécessaire.</p>", `<label>Finalité<select name="f" required><option value="">Choisir</option>${Object.entries(FINALITES).map(([k, t]) => `<option value="${k}">${t}</option>`).join("")}</select></label><label>Messages voisins, pour comprendre le contexte<select name="v"><option value="0">Aucun</option><option value="2">2 avant et 2 après</option><option value="5">5 avant et 5 après</option></select></label>${DUREES}${champ("motif", "Référence de l’incident, sans nom ni adresse", 200)}`, "Préserver", async f => { await rpc("preserver_signalement", { p_signalement: +id, p_finalite: f.get("f"), p_motif: f.get("motif"), p_jours: +f.get("j"), p_voisins: +f.get("v") }); dire("Preuve préservée"); dessinerAdmin() }),
  consulter: id => choisir(`Consulter le dossier ${id}`, "<p>Votre lecture sera inscrite au journal.</p>", champ("motif", "Motif de la consultation", 150), "Consulter", async f => { const l = await rpc("consulter_preuve", { p_id: +id, p_motif: f.get("motif") });
    ouvrir(`<h2>Dossier ${id}</h2>${l.map(p => `<p class="doux">${esc(p.auteur || "Auteur inconnu")}, ${p.nature === "signalé" ? "<b>message signalé</b>" : "message voisin"}. ${ecrit(p.ecrit_le)}.${p.signale_le ? ` Signalé le ${dateHeure(p.signale_le)}.` : ""}${p.source === "original" ? "" : " Le message original avait disparu avant la préservation : ce texte est la copie prise au signalement."}${p.intacte ? "" : ', <span class="etat mal">copie altérée</span>'}</p><p class="extrait">${esc(p.texte)}</p>`).join("")}<div class="btns"><button class="btn2" type="button" data-fermer>Fermer</button></div>`) }),
  prolonger: id => choisir(`Réexaminer le dossier ${id}`, "<p>Prolongez seulement si la conservation reste nécessaire. La durée compte à partir d’aujourd’hui. Votre décision est enregistrée et ne pourra pas être modifiée.</p>", `<label>Situation<select name="s" required><option value="">Choisir</option>${Object.entries(SITUATIONS).map(([k, t]) => `<option value="${k}">${t}</option>`).join("")}</select></label><label>Durée<select name="j"><option value="30">30 jours</option><option value="60">60 jours</option><option value="90">90 jours</option></select></label>${champ("motif", "Pourquoi est-ce encore nécessaire aujourd’hui ? Sans nom ni adresse", 300)}`, "Prolonger", async f => { await rpc("prolonger_preuve", { p_id: +id, p_jours: +f.get("j"), p_situation: f.get("s"), p_motif: f.get("motif") }); dire("Réexamen enregistré"); dessinerAdmin() }),
  historique: async id => { const l = await rpc("lister_reexamens", { p_id: +id }); ouvrir(`<h2>Réexamens du dossier ${id}</h2>${l.map((r, i) => `<p class="doux"><b>N° ${i + 1}</b>, ${dateHeure(r.decide_le)}, par ${esc(r.decide_par || "l’équipe technique")}. ${SITUATIONS[r.situation]}. Échéance du ${jourAn(r.ancienne_echeance)} portée au ${jourAn(r.nouvelle_echeance)}.</p><p class="extrait">${esc(r.motif)}</p>`).join("")}<div class="btns"><button class="btn2" type="button" data-fermer>Fermer</button></div>`) },
  geler: id => choisir(`Placer le dossier ${id} sous préservation judiciaire ?`, "<p>Plus rien ne pourra l’effacer, ni vous, ni l’échéance, tant qu’elle ne sera pas levée.</p>", champ("motif", "Référence de la demande, sans nom ni adresse", 200), "Préserver", async f => { await rpc("poser_preservation_judiciaire", { p_id: +id, p_reference: f.get("motif") }); dessinerAdmin() }),
  lever: id => choisir(`Lever la préservation judiciaire du dossier ${id} ?`, "<p>Le dossier restera protégé trois jours, puis pourra être effacé. Ne la levez qu’avec l’accord de l’autorité qui l’a demandée.</p>", champ("motif", "Motif de la levée, sans nom ni adresse", 300), "Lever", async f => { await rpc("lever_preservation_judiciaire", { p_id: +id, p_motif: f.get("motif") }); dessinerAdmin() }),
  clore: id => choisir(`Clore le dossier ${id} ?`, "<p>Les copies seront effacées. C’est définitif.</p>", champ("motif", "Motif de la clôture", 150), "Clore et effacer", async f => { await rpc("clore_preuve", { p_id: +id, p_motif: f.get("motif") }); dessinerAdmin() }),
  retablir: async id => { await rpc("retablir_membre", { p_user: id }); dessinerAdmin() }, retirer: async id => { await rpc("traiter_signalement", { p_id: +id, p_retirer: true }); dessinerAdmin() }, classer: async id => { await rpc("traiter_signalement", { p_id: +id, p_retirer: false }); dessinerAdmin() },
  inviter: async () => { montrerCode("Code d’invitation", await rpc("creer_invitation"), "Il sert une seule fois et expire après 14 jours."); dessinerAdmin() }, revoquer: async id => { await rpc("revoquer_invitation", { p_id: id }); dessinerAdmin() }, "retirer-domaine": async id => { await rpc("retirer_domaine", { p_domaine: id }); dessinerAdmin() },
  salon: async (id, n, b) => { await rpc("ouvrir_salon", { p_id: id, p_ouvert: b.getAttribute("aria-checked") !== "true" }); dessinerAdmin() },
  inscriptions: async (id, n, b) => { await rpc("changer_reglages", { p: { inscriptions_ouvertes: b.getAttribute("aria-checked") !== "true" } }); dessinerAdmin() },
  ouvert: (id, n, b) => { const o = b.getAttribute("aria-checked") === "true"; choisir(o ? "Fermer La Caserne ?" : "Ouvrir La Caserne ?", `<p>${o ? "Toutes les conversations seront coupées immédiatement, pour tous." : "Les membres vérifiés pourront lire et écrire."}</p>`, "", o ? "Fermer" : "Ouvrir", async () => { await rpc("changer_reglages", { p: { ouvert: !o } }); await relireCompte(); dessinerAdmin() }) },
  dossier: async () => { const d = await rpc("export_partenaires"), v = x => x ?? "moins de 5", L = [["La Caserne, indicateurs agrégés au " + d.au], [d.methode], [], ["Membres vérifiés", v(d.membres_verifies)], [], ["Profession", "Membres"], ...Object.entries(d.professions).map(([k, n]) => [METIERS[k], n]), [], ["Mois", "Inscriptions", "Membres", "Actifs par jour", "Actifs par semaine", "Actifs par mois", "Pic simultané", "Messages", "Fidélité mensuelle (%)"], ...d.mois.map(m => [m.mois, v(m.inscriptions), v(m.membres), v(m.actifs_par_jour), v(m.actifs_par_semaine), v(m.actifs_par_mois), v(m.pic_simultane), v(m.messages), m.fidelite_mensuelle_pct ?? "non significatif"])];
    const u = URL.createObjectURL(new Blob(["\uFEFF" + L.map(l => l.map(c => `"${String(c).replace(/"/g, '""')}"`).join(";")).join("\r\n")], { type: "text/csv" })), a = document.createElement("a"); a.href = u; a.download = `la-caserne-indicateurs-${d.au}.csv`; a.click(); setTimeout(() => URL.revokeObjectURL(u), 1000) },
};
page.onclick = e => { const b = e.target.closest("[data-a]"); if (b) tenter(async () => ACTIONS[b.dataset.a](b.dataset.id, b.dataset.nom, b), b) };
page.onsubmit = e => { if (e.target.id !== "f-dom") return; e.preventDefault(); tenter(async () => { await rpc("approuver_domaine", { p_domaine: $("#d-nom").value.replace(/^@/, "") }); dessinerAdmin() }) };
page.onchange = e => { const t = e.target; if (t.dataset.reglage) tenter(async () => { await rpc("changer_reglages", { p: { [t.dataset.reglage]: +t.value } }); dire("Réglage enregistré") });
  if (t.dataset.droit) tenter(async () => { const c = Object.fromEntries([...t.closest(".droits").querySelectorAll("input")].map(i => [i.dataset.droit, i.checked])); if (t.dataset.droit === "habilite") await rpc("definir_habilitation", { p_user: t.dataset.id, p_oui: t.checked }); else await rpc("definir_droits", { p_user: t.dataset.id, p_moderateur: c.moderateur, p_verificateur: c.verificateur, p_administrateur: c.administrateur }); dire("Droits enregistrés") }).then(() => dessinerAdmin()) };

/* ---------- Navigation ---------- */
const router = () => { const h = location.hash.slice(1); ecran = ["salons", "admin"].includes(h) ? h : "accueil"; if (ecran === "salons" && !dedans()) ecran = "verrou"; if (!prete || (ecran === "admin" && !compte)) ecran = ecran === "admin" && prete ? "verrou" : prete ? ecran : "accueil";
  $$(".ecran").forEach(x => x.hidden = x.id !== "e-" + ecran); document.body.className = "ecran-" + ecran; caler();
  if (ecran === "accueil") { dessinerFacade(); dessinerAcces() } if (ecran === "verrou") dessinerVerrou(); if (ecran === "salons") { vue($("#e-salons").dataset.vue || "chat"); if (ici) nonLus.delete(ici); ouvrirSalons() } if (ecran === "admin") dessinerAdmin() };
addEventListener("hashchange", router);
(async () => { boutonTheme(); router(); if (!prete) return;
  const total = async () => { if (compte) return; const { data } = await sb.rpc("presents_total"); totalPublic = data; if (ecran === "accueil") dessinerFacade() };
  const { data } = await sb.auth.getSession(); if (data.session) { await relireCompte(); router() } total(); setInterval(total, 120000);
  sb.auth.onAuthStateChange(ev => { if (ev === "SIGNED_OUT" && compte) setTimeout(() => sortir(true)) }); setInterval(() => { if (compte && !dedans() && !document.hidden) relireCompte() }, 30000) })();
}
