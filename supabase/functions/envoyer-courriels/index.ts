// Envoie les e-mails de décision, de modération et d'alerte à l'équipe, appelée par la base quand il y en a.
// Secrets : CASERNE_TACHES, BREVO_API_KEY, CASERNE_EXPEDITEUR.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const cleServeur = () => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? ""); if (k.default) return k.default as string; } catch { /* ancien format */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const egal = (a: string, b: string) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

// Adresse de la page : production par défaut. CASERNE_ADRESSE (facultatif) la remplace ; sinon la page d'essai déclarée dans CASERNE_ORIGINE_TEST est utilisée.
const PAGE = (Deno.env.get("CASERNE_ADRESSE") || (Deno.env.get("CASERNE_ORIGINE_TEST") ?? "").replace(/\/$/, "") || "https://sssm.fr/caserne").replace(/\/*$/, "/");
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

type Courriel = { id: number; pseudo: string; genre: "acceptation" | "refus" | "complement" | "moderation" | "alerte"; motif: string | null; adresse: string; contexte?: string | null };
// On ne parle d'une photo que si une photo a été fournie. Sans information, on n'affirme rien
const effacee = (c: Courriel) => c.contexte === "carte" ? ["L'image de votre justificatif est devenue illisible, puis est effacée dans les minutes qui suivent."] : [];
export const rediger = (c: Courriel) => {
  const bonjour = `Bonjour ${c.pseudo},`, motif = c.motif ?? "";
  const [subject, corps]: [string, Corps] = {
    acceptation: ["Bienvenue à La Caserne", { titre: "Les portes vous sont ouvertes", lignes: [bonjour, c.contexte === "parrain" ? "Votre parrainage a été examiné et votre accès est validé." : c.contexte === "carte" ? "Votre justificatif a été contrôlé et votre accès est validé." : "Votre accès est validé."], bouton: ["Entrer dans La Caserne", PAGE], fin: effacee(c) }],
    refus: ["Votre demande d'accès à La Caserne", { titre: "Votre demande n'a pas pu être validée", lignes: [bonjour, c.contexte === "parrain" ? "Votre parrainage a été examiné par une personne de l'équipe." : c.contexte === "carte" ? "Votre justificatif a été examiné par une personne de l'équipe." : "Votre demande a été examinée par une personne de l'équipe."], encadre: `Motif : ${motif}`, bouton: ["Présenter une autre preuve", PAGE], fin: ["Vous avez 7 jours pour présenter une autre preuve. Ensuite, votre compte sera supprimé automatiquement.", ...effacee(c)] }],
    complement: ["La Caserne : un complément est nécessaire", { titre: "Il manque un élément à votre dossier", lignes: [bonjour, "Voici ce qui est attendu :"], encadre: motif, bouton: ["Compléter ma demande", PAGE], fin: ["Reconnectez-vous si la page vous le demande : elle s'ouvrira directement sur votre demande.", "Ne répondez pas à cet e-mail, et n'envoyez jamais de justificatif par e-mail."] }],
    // Texte complet préparé par la base, à partir de motifs prédéfinis. Ni extrait du message, ni mention de la personne qui a signalé
    moderation: ["La Caserne : une décision vous concerne", { titre: "Une décision vous concerne", lignes: [bonjour, motif], bouton: ["Ouvrir La Caserne", PAGE] }],
    alerte: [c.contexte === "urgent" ? "La Caserne : incident prioritaire" : "La Caserne : à faire aujourd'hui", { titre: c.contexte === "urgent" ? "Un incident prioritaire vous attend" : "Votre point du jour", lignes: [bonjour, motif], bouton: ["Ouvrir l'administration", `${PAGE}#admin`] }],
  }[c.genre] as [string, Corps];
  return { subject, ...composer(corps) };
};

// Le détail reste dans les journaux Supabase, sans adresse ni code. Cause fréquente d'un 401 : Brevo bloque les adresses IP inconnues.
const signalerBrevo = async (r: Response | null) => { const t = r ? await r.text().catch(() => "") : ""; console.error("Brevo a refusé l'envoi", r?.status ?? "réseau", /unrecogni[sz]ed IP/i.test(t) ? "IP inconnue : désactiver le blocage dans Brevo > Security > Authorized IPs" : ""); };

Deno.serve(async (req: Request) => {
  const attendu = Deno.env.get("CASERNE_TACHES") ?? "";
  if (attendu.length < 32 || !egal(req.headers.get("x-caserne") ?? "", attendu)) return new Response("Refusé", { status: 401 });
  const base = createClient(Deno.env.get("SUPABASE_URL")!, cleServeur(), { auth: { persistSession: false } });
  const brevo = Deno.env.get("BREVO_API_KEY");
  if (!brevo) return new Response("Non configuré", { status: 500 });
  const { data, error } = await base.rpc("serveur_courriels_a_envoyer");
  if (error) return new Response("Erreur base", { status: 500 });
  let n = 0;
  for (const c of (data ?? []) as Courriel[]) {
    const r = await fetch("https://api.brevo.com/v3/smtp/email", { method: "POST", headers: { "api-key": brevo, "content-type": "application/json" },
      body: JSON.stringify({ sender: { name: "La Caserne", email: Deno.env.get("CASERNE_EXPEDITEUR") ?? "contact@sssm.fr" }, to: [{ email: c.adresse }], ...rediger(c) }) }).catch(() => null);
    if (r?.ok) { await base.rpc("serveur_courriel_envoye", { p_id: c.id }); n++; }
    else await signalerBrevo(r); // nouvel essai dans 5 minutes, cinq fois au plus
  }
  return new Response(String(n));
});
