// Efface réellement les justificatifs (API Storage), appelée toutes les 10 minutes par la base.
// Secret à créer : CASERNE_TACHES (32 caractères aléatoires au moins).
import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const cleServeur = () => { try { const k = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS") ?? ""); if (k.default) return k.default as string; } catch { /* ancien format */ } return Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!; };
const egal = (a: string, b: string) => { if (a.length !== b.length) return false; let d = 0; for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i); return d === 0; };

Deno.serve(async (req: Request) => {
  const attendu = Deno.env.get("CASERNE_TACHES") ?? "";
  if (attendu.length < 32 || !egal(req.headers.get("x-caserne") ?? "", attendu)) return new Response("Refusé", { status: 401 });
  const base = createClient(Deno.env.get("SUPABASE_URL")!, cleServeur(), { auth: { persistSession: false } });
  const { data, error } = await base.rpc("serveur_fichiers_a_effacer");
  if (error) return new Response("Erreur base", { status: 500 });
  const chemins = (data ?? []) as string[];
  if (!chemins.length) return new Response("0");
  const fait = await base.storage.from("justificatifs").remove(chemins);
  if (fait.error) return new Response("Erreur stockage", { status: 500 }); // la file est conservée, nouvel essai au prochain passage
  await base.rpc("serveur_fichiers_effaces", { p_chemins: chemins });
  return new Response(String(chemins.length));
});
