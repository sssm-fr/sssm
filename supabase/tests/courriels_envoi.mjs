// Exécute la vraie fonction « envoyer-courriels » avec une base et un Brevo simulés : ce qui part, ce qui est retiré de la file, ce qui est réessayé.
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import { fileURLToPath } from "node:url";
const ici = path.dirname(fileURLToPath(import.meta.url)), CLE = "x".repeat(40), env = { CASERNE_TACHES: CLE, BREVO_API_KEY: "fictive", SUPABASE_URL: "http://base", SUPABASE_SERVICE_ROLE_KEY: "fictive", CASERNE_EXPEDITEUR: "contact@sssm.fr" };
let traiter, file = [], retires = [], envois = [], etat = 201; globalThis.Deno = { env: { get: k => env[k] }, serve: f => { traiter = f } };
globalThis.__client = () => ({ rpc: async (n, a) => n === "serveur_courriels_a_envoyer" ? { data: file } : (retires.push(a.p_id), { data: null }) });
const tmp = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "envoi-")), "f.ts"); fs.writeFileSync(tmp, fs.readFileSync(path.join(ici, "../functions/envoyer-courriels/index.ts"), "utf8").replace(/import \{ createClient \}.*\n/, "const createClient: any = (globalThis as any).__client;\n")); await import(tmp);
globalThis.fetch = async (u, o) => { envois.push({ u, ...JSON.parse(o.body) }); return new Response("{}", { status: etat }) }; console.error = () => {};
let ko = 0; const T = (n, ok) => { console.log((ok ? "ok    " : "ECHEC ") + n); ok || ko++ }, appel = cle => traiter(new Request("http://f", { method: "POST", headers: { "x-caserne": cle } }));
file = [{ id: 7, pseudo: "TestBeta", adresse: "candidat@essai.invalid", genre: "complement", motif: "Photo floue, merci d’en envoyer une nouvelle.", contexte: null }];
T("sans la clé des tâches : refusé, rien ne part", (await appel("faux")).status === 401 && !envois.length);
const r = await appel(CLE), m = envois[0]; T("complément : un e-mail, une seule personne", r.status === 200 && await r.text() === "1" && envois.length === 1 && m.to.length === 1 && m.to[0].email === "candidat@essai.invalid");
T("complément : le texte saisi est dans les deux versions", m.textContent.includes("Photo floue, merci") && m.htmlContent.includes("Photo floue, merci")); T("complément : objet clair et lien vers la page", /complément/.test(m.subject) && m.htmlContent.includes("/caserne/")); T("envoyé : retiré de la file", retires.join() === "7");
etat = 500; envois = []; retires = []; await appel(CLE); T("Brevo en panne : gardé dans la file pour un nouvel essai", envois.length === 1 && !retires.length); process.exit(ko);
