// Envoie un code à 6 chiffres à l'adresse institutionnelle d'un inscrit.
// Confirmer une adresse complète un dossier : cela ne permet jamais une admission à soi seul.
// L'adresse n'est jamais enregistrée : la base ne reçoit que le domaine et une empreinte HMAC.
// Secrets à créer : BREVO_API_KEY, CASERNE_HMAC (32 caractères aléatoires au moins), CASERNE_EXPEDITEUR.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";

// CASERNE_ORIGINE_TEST (facultatif) : adresse complète de la page d'essai. À supprimer après les essais.
const ORIGINES = ["https://sssm.fr", Deno.env.get("CASERNE_ORIGINE_TEST") ?? ""].filter(Boolean);
const ENTETES = { "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info", "Vary": "Origin", "Content-Type": "application/json" };

// Boîtes partagées : elles ne prouvent rien sur une personne
const PARTAGEES = /^(contact|accueil|info|infos|secretariat|courrier|direction|recrutement|rh|sssm|ssm|sdis|sante|medical|infirmerie|pharmacie|pui|formation|codis|cta|cis|centre|garde|standard|communication|admin|webmaster|postmaster|no-?reply|support|service|groupement|etat-?major)([._-]|\d|$)/;
export const analyser = (saisie: unknown) => {
  const m = String(saisie ?? "").trim().toLowerCase().match(/^([a-z0-9._'-]{1,64})(?:\+[^@\s]*)?@([a-z0-9.-]{3,253})$/);
  if (!m || PARTAGEES.test(m[1])) return null;
  return { adresse: `${m[1]}@${m[2]}`, domaine: m[2], nominatif: /^[a-z'-]{1,}[._-][a-z'-]{2,}\d{0,2}$/.test(m[1]) };
};
const empreinte = async (texte: string, secret: string) => {
  const e = new TextEncoder(), cle = await crypto.subtle.importKey("raw", e.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return [...new Uint8Array(await crypto.subtle.sign("HMAC", cle, e.encode(texte)))].map((o) => o.toString(16).padStart(2, "0")).join("");
};
const h = (t: string) => t.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
type Corps = { titre: string; lignes: string[]; encadre?: string; bouton?: [string, string]; fin?: string[] };
const SIGNATURE = "La Caserne, communauté indépendante animée par SSSM.FR. Ce n'est pas un service des SDIS ni du ministère de l'Intérieur.";
// Deux versions du même message : texte brut et HTML. Tout contenu saisi est neutralisé ; aucun lien de suivi, aucune image cachée
export const composer = (c: Corps) => ({
  textContent: [c.titre, ...c.lignes, c.encadre, c.bouton && `${c.bouton[0]} : ${c.bouton[1]}`, ...(c.fin ?? []), `${SIGNATURE}\nUne question : contact@sssm.fr`].filter(Boolean).join("\n\n"),
  htmlContent: `<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><meta name="color-scheme" content="light"><title>${h(c.titre)}</title></head><body style="margin:0;padding:0;background:#eef1f6"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#eef1f6"><tr><td align="center" style="padding:20px 10px"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#ffffff;font-family:Arial,Helvetica,sans-serif;color:#0b1730">
<tr><td style="background:#071126;border-bottom:5px solid #b5161e;padding:14px 22px"><table role="presentation" cellpadding="0" cellspacing="0"><tr><td><img src="https://sssm.fr/apple-touch-icon.png" width="44" height="44" alt="SSSM.FR" style="display:block;border-radius:22px"></td><td style="padding-left:12px;color:#ffffff;font-size:19px;font-weight:bold">La Caserne</td></tr></table></td></tr>
<tr><td style="padding:26px 22px 8px;font-size:16px;line-height:1.55"><h1 style="margin:0 0 14px;font-size:21px;line-height:1.3">${h(c.titre)}</h1>${c.lignes.map((l) => `<p style="margin:0 0 14px">${h(l).replace(/\n/g, "<br>")}</p>`).join("")}${c.encadre ? `<p style="margin:0 0 16px;padding:12px 16px;background:#f1f4f8;border-left:4px solid #b5161e">${h(c.encadre).replace(/\n/g, "<br>")}</p>` : ""}${c.bouton ? `<p style="margin:6px 0 20px"><a href="${h(c.bouton[1])}" style="display:inline-block;background:#b5161e;color:#ffffff;font-weight:bold;text-decoration:none;padding:13px 22px;border-radius:6px">${h(c.bouton[0])}</a></p>` : ""}${(c.fin ?? []).map((l) => `<p style="margin:0 0 14px;font-size:14px;color:#4c5a75">${h(l)}</p>`).join("")}</td></tr>
<tr><td style="padding:14px 22px 22px;border-top:1px solid #d2d9e4;font-size:13px;line-height:1.5;color:#4c5a75">${h(SIGNATURE)} Une question : contact@sssm.fr</td></tr></table></td></tr></table></body></html>`,
});
const code6 = () => { const t = new Uint32Array(1); do crypto.getRandomValues(t); while (t[0] >= 4_294_000_000); return String(t[0] % 1_000_000).padStart(6, "0"); };
const cleServeur = () => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? ""); if (k.default) return k.default as string; } catch { /* ancien format */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };

// Le détail reste dans les journaux Supabase, sans adresse ni code. Cause fréquente d'un 401 : Brevo bloque les adresses IP inconnues.
const signalerBrevo = async (r: Response | null) => { const t = r ? await r.text().catch(() => "") : ""; console.error("Brevo a refusé l'envoi", r?.status ?? "réseau", /unrecogni[sz]ed IP/i.test(t) ? "IP inconnue : désactiver le blocage dans Brevo > Security > Authorized IPs" : ""); };

Deno.serve(async (req: Request) => {
  const o = req.headers.get("Origin") ?? "", entetes = { ...ENTETES, "Access-Control-Allow-Origin": ORIGINES.includes(o) ? o : ORIGINES[0] };
  const repondre = (statut: number, message: string) => new Response(JSON.stringify({ message }), { status: statut, headers: entetes });
  if (req.method === "OPTIONS") return new Response(null, { headers: entetes });
  if (req.method !== "POST") return repondre(405, "Méthode refusée");
  const secret = Deno.env.get("CASERNE_HMAC") ?? "", brevo = Deno.env.get("BREVO_API_KEY") ?? "";
  if (secret.length < 32 || !brevo) return repondre(500, "Service non configuré");
  const base = createClient(Deno.env.get("SUPABASE_URL")!, cleServeur(), { auth: { persistSession: false } });
  const { data } = await base.auth.getUser((req.headers.get("Authorization") ?? "").replace(/^Bearer /i, ""));
  if (!data?.user) return repondre(401, "Connectez-vous d’abord");
  const a = analyser((await req.json().catch(() => ({})))?.adresse);
  if (!a) return repondre(400, "Saisissez votre adresse individuelle, pas une boîte partagée");
  const code = code6();
  const { error } = await base.rpc("serveur_creer_code", { p_user: data.user.id, p_domaine: a.domaine, p_empreinte: await empreinte(a.adresse, secret), p_nominatif: a.nominatif, p_code: code });
  if (error) {
    const connu = /non approuvé|déjà utilisée|Trop rapide/.test(error.message);
    return repondre(error.message.includes("Trop rapide") ? 429 : 400, connu ? (error.message.includes("Trop rapide") ? "Trois codes par jour au maximum" : error.message) : "Demande impossible");
  }
  const r: Response | null = await fetch("https://api.brevo.com/v3/smtp/email", {
    method: "POST", headers: { "api-key": brevo, "content-type": "application/json" },
    body: JSON.stringify({ sender: { name: "La Caserne", email: Deno.env.get("CASERNE_EXPEDITEUR") ?? "contact@sssm.fr" }, to: [{ email: a.adresse }], subject: "Votre code La Caserne", ...composer({ titre: "Votre code de confirmation", lignes: ["Saisissez ce code dans La Caserne pour confirmer votre adresse professionnelle. Il est valable 15 minutes."], encadre: code,
        fin: ["Cette confirmation complète votre dossier, sans remplacer un justificatif professionnel ou un parrainage.", "Vous n'avez rien demandé ? Ignorez ce message : sans le code, rien ne se passe."] }) }),
  }).catch(() => null);
  if (r?.ok) return repondre(200, "Code envoyé");
  await signalerBrevo(r);
  return repondre(502, "L’envoi a échoué, réessayez plus tard");
});
