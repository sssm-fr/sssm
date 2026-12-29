/* Projet Supabase « La Caserne » (Paris, offre gratuite). Ces deux valeurs sont publiques par nature.
   N'écrivez JAMAIS ici la clé « secret » ou « service_role » : la page refuserait de démarrer. */
window.CASERNE = {
  url: "https://wrhnhvuqyfkofopwpjhk.supabase.co",
  cle: "sb_publishable_rxKTudJxIq9eucktMmed5w_SX3c3fwN", // clé « publishable », qui commence par sb_publishable_
  captcha: "0x4AAAAAAHF2fU6np6SfE-zv", // clé de SITE Turnstile, publique. La clé secrète va uniquement dans Supabase
  contact: "contact@sssm.fr",
  /* Vraies photographies des salons, une par salon, à déposer dans caserne/photos/. Sans crédit, une photo n'est pas affichée.
     N'ajoutez qu'une photo dont l'auteur a donné son accord écrit : ni visage reconnaissable, ni patient, ni document, ni écran, ni plan. Largeur conseillée : 1200 px, WebP, moins de 80 Ko.
     Exemple : cafe: { fichier: "cafe.webp", credit: "Prénom Nom, centre de secours de Ville" } */
  photos: {},
  /* Portes montrées aux visiteurs, sans aucun chiffre */
  portes: ["Le café du SSSM", "Infirmiers", "Médecins", "Autres professions de santé", "Formation et pratiques professionnelles"],
};
