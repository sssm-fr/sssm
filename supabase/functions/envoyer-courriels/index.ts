// Envoie les e-mails de décision, de modération et d'alerte à l'équipe, appelée par la base quand il y en a.
// Secrets : CASERNE_TACHES, BREVO_API_KEY, CASERNE_EXPEDITEUR.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const cleServeur = () => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? ""); if (k.default) return k.default as string; } catch { /* ancien format */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const egal = (a: string, b: string) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

type Courriel = { id: number; pseudo: string; genre: "acceptation" | "refus" | "complement" | "moderation" | "alerte"; motif: string | null; adresse: string };
const PIED = "\n\nLa Caserne, communauté indépendante animée par SSSM.FR.\nCe n'est pas un service des SDIS ni du ministère de l'Intérieur. Une question : contact@sssm.fr";
// Texte brut : aucun contenu saisi ne peut devenir du code, et aucun lien de suivi
export const rediger = (c: Courriel) => ({
  acceptation: { subject: "Bienvenue à La Caserne", textContent: `Bonjour ${c.pseudo},\n\nVotre appartenance professionnelle est vérifiée : les portes de La Caserne vous sont ouvertes.\n\nConnectez-vous sur https://sssm.fr/caserne/\n\nLa preuve que vous aviez fournie est effacée.${PIED}` },
  refus: { subject: "Votre demande d'accès à La Caserne", textContent: `Bonjour ${c.pseudo},\n\nNous n'avons pas pu valider votre demande.\nMotif : ${c.motif}\n\nLa preuve fournie est effacée. Vous avez 7 jours pour en présenter une autre depuis https://sssm.fr/caserne/, puis votre compte sera supprimé automatiquement.${PIED}` },
  complement: { subject: "La Caserne : un complément est nécessaire", textContent: `Bonjour ${c.pseudo},\n\nPour examiner votre demande, il nous manque un élément :\n${c.motif}\n\nRépondez depuis https://sssm.fr/caserne/, et non à cet e-mail. N'envoyez jamais votre carte par e-mail.${PIED}` },
  // Texte complet préparé par la base, à partir de motifs prédéfinis. Ni extrait du message, ni mention de la personne qui a signalé
  moderation: { subject: "La Caserne : une décision vous concerne", textContent: `Bonjour ${c.pseudo},\n\n${c.motif}${PIED}` },
  alerte: { subject: "La Caserne : à faire", textContent: `Bonjour ${c.pseudo},\n\n${c.motif}\n\nhttps://sssm.fr/caserne/#admin${PIED}` },
}[c.genre]);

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
