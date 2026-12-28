/* La Caserne, maquette : TOUT est inventé (pseudonymes, messages, chiffres, codes). */
const METIERS = { med: "Médecin", inf: "Infirmier", pha: "Pharmacien", vet: "Vétérinaire", psy: "Psychologue" };
const STATUTS = { dispo: "Disponible", garde: "De garde", occupe: "Occupé", absent: "Absent" };

const SALONS = [
  { id: "cafe", nom: "Le café du SSSM", sujet: "On pousse la porte, on dit bonjour, on reste un peu.", actif: true, nonlus: 0 },
  { id: "infirmiers", nom: "Infirmiers", sujet: "Le quotidien des infirmiers, ouvert à tous.", actif: true, nonlus: 7 },
  { id: "medecins", nom: "Médecins", sujet: "Entre médecins, ouvert à tous.", actif: true, nonlus: 3 },
  { id: "autres", nom: "Autres professions de santé", court: "Autres professions", sujet: "Pharmaciens, vétérinaires, psychologues et tous les autres.", actif: true, nonlus: 0 },
  { id: "formation", nom: "Formation et pratiques professionnelles", court: "Formation et pratiques", sujet: "Révisions, méthodes, organisation, matériel.", actif: true, nonlus: 2,
    rappel: "Aucun cas de patient ici, même anonymisé. Ni lieu, ni date, ni détail d’intervention." },
  /* Activés progressivement après la bêta */
  { id: "pharmaciens", nom: "Pharmaciens", sujet: "PUI, logistique et bonne humeur.", actif: false, nonlus: 0 },
  { id: "veterinaires", nom: "Vétérinaires", sujet: "Poils, plumes et écailles.", actif: false, nonlus: 0 },
  { id: "psychologues", nom: "Psychologues", sujet: "Soutien, écoute et métier.", actif: false, nonlus: 0 },
];

/* dep : affiché seulement si la personne l'a choisi, et jamais quand elle est « De garde » */
const GENS = [
  { p: "Noctambule", m: "med", s: "garde", salon: "cafe", moi: true, role: "Administrateur" },
  { p: "Luciole", m: "inf", s: "garde", salon: "cafe", role: "Modérateur" },
  { p: "Docteur Sirocco", m: "med", s: "dispo", salon: "cafe", dep: "Hérault" },
  { p: "Pimprenelle", m: "inf", s: "dispo", salon: "cafe" },
  { p: "Galénique", m: "pha", s: "dispo", salon: "cafe", dep: "Nord" },
  { p: "Véto des cimes", m: "vet", s: "dispo", salon: "cafe" },
  { p: "Ricochet", m: "inf", s: "occupe", salon: "cafe" },
  { p: "Grand Duc", m: "med", s: "garde", salon: "cafe" },
  { p: "Tisane", m: "psy", s: "dispo", salon: "cafe" },
  { p: "Garance", m: "med", s: "dispo", salon: "medecins" },
  { p: "Stétho d’or", m: "med", s: "garde", salon: "medecins" },
  { p: "Marmotte", m: "med", s: "absent", salon: "medecins" },
  { p: "Capitaine Pansement", m: "inf", s: "garde", salon: "infirmiers" },
  { p: "Épinette", m: "inf", s: "dispo", salon: "infirmiers", dep: "Vosges" },
  { p: "Vol de nuit", m: "inf", s: "garde", salon: "infirmiers" },
  { p: "Colibri", m: "inf", s: "dispo", salon: "infirmiers" },
  { p: "Papier bulle", m: "pha", s: "dispo", salon: "autres" },
  { p: "Bigorneau", m: "pha", s: "occupe", salon: "autres" },
  { p: "Bucéphale", m: "vet", s: "dispo", salon: "autres" },
  { p: "Première de cordée", m: "inf", s: "dispo", salon: "formation", role: "Modérateur" },
  { p: "Bachotage", m: "inf", s: "dispo", salon: "formation" },
  { p: "Oral blanc", m: "med", s: "dispo", salon: "formation" },
  { p: "Rose des vents", m: "med", s: "dispo", salon: "formation" },
  { p: "Boussole", m: "inf", s: "dispo", salon: "formation" },
];

/* t : minutes avant maintenant ; r : index du message auquel on répond ; e : entrée dans le salon */
const MESSAGES = {
  cafe: [
    { p: "Pimprenelle", t: 34, x: "Bonsoir la compagnie ! Il reste une place près de la machine à café ?" },
    { p: "Docteur Sirocco", t: 33, x: "Toujours. Par contre le café, c’est à tes risques et périls." },
    { p: "Luciole", t: 31, x: "J’ai apporté un gâteau aux noix. Virtuel, donc zéro calorie 🍰" },
    { e: "Galénique", t: 27 },
    { p: "Galénique", t: 26, x: "J’ai entendu « gâteau »." },
    { p: "Grand Duc", t: 22, x: "Question existentielle : film ou série quand on n’arrive pas à dormir ?" },
    { p: "Véto des cimes", t: 21, x: "Documentaire sur les loutres. Imbattable.", r: 5 },
    { p: "Tisane", t: 19, x: "Je valide les loutres. Et une vraie tisane, pas un cinquième café 😉" },
    { e: "Ricochet", t: 12 },
    { p: "Ricochet", t: 11, x: "Salut tout le monde ! Première fois ici, c’est plus vivant que ma salle de repos." },
    { p: "Luciole", t: 10, x: "Bienvenue Ricochet ! Fais comme chez toi, les mugs sont à gauche.", r: 9 },
    { p: "Docteur Sirocco", t: 4, x: "Qui sera au congrès l’an prochain ? On pourrait enfin mettre des visages sur les pseudos." },
  ],
  medecins: [
    { p: "Garance", t: 48, x: "Quelqu’un a déjà animé une formation secourisme avec un budget de zéro euro ?" },
    { p: "Stétho d’or", t: 45, x: "Oui : du carton, du ruban adhésif et beaucoup de théâtre." },
    { p: "Garance", t: 9, x: "Je prends. Surtout le théâtre." },
  ],
  infirmiers: [
    { p: "Capitaine Pansement", t: 40, x: "Concours du sac le mieux rangé : je mets le mien en jeu." },
    { p: "Colibri", t: 38, x: "Le mien est rangé. Je ne retrouve rien, mais il est rangé 😅" },
    { p: "Vol de nuit", t: 14, x: "Étiquettes de couleur. Ça a changé ma vie.", r: 1 },
    { p: "Épinette", t: 6, x: "Je veux bien la liste de tes couleurs !" },
  ],
  autres: [
    { p: "Papier bulle", t: 55, x: "Inventaire terminé. Je peux enfin regarder autre chose qu’un tableur." },
    { p: "Bigorneau", t: 52, x: "Courage, il y en a un autre l’an prochain." },
    { p: "Bucéphale", t: 20, x: "Un vétérinaire passe la tête. J’accepte toute visite, même à deux pattes." },
  ],
  pharmaciens: [], veterinaires: [], psychologues: [],
  formation: [
    { p: "Rose des vents", t: 70, x: "Comment organisez-vous l’accueil des nouveaux volontaires ? Parrainage, livret, les deux ?" },
    { p: "Boussole", t: 66, x: "Les deux chez nous. Le parrain compte plus que le livret, de loin.", r: 0 },
    { p: "Bachotage", t: 30, x: "Oral blanc ce soir à 21 h, il reste deux places pour jouer le jury." },
    { p: "Oral blanc", t: 28, x: "J’en prends une. Je serai un jury bienveillant, promis." },
    { p: "Première de cordée", t: 8, x: "Et moi l’autre. Je serai le méchant jury 😈" },
  ],
};

/* Messages qui arrivent en direct pendant la démonstration */
const DIRECT = {
  cafe: [
    { p: "Grand Duc", x: "Moi, si on me garantit une vraie machine à expresso sur place." },
    { p: "Pimprenelle", x: "Je viens. Je porterai un badge « Pimprenelle », ça va surprendre à l’accueil 😄" },
    { p: "Véto des cimes", x: "On fait une table « La Caserne » ? Avec des loutres dessus." },
    { p: "Tisane", x: "Idée adoptée à l’unanimité des insomniaques." },
    { p: "Galénique", x: "Je m’occupe du gâteau. Un vrai, cette fois." },
  ],
  medecins: [{ p: "Stétho d’or", x: "Je peux te prêter mon plus beau carton." }],
  infirmiers: [{ p: "Vol de nuit", x: "Je la recopie et je te la poste ici demain." }],
  autres: [{ p: "Papier bulle", x: "Merci pour le soutien moral 🙃" }],
  formation: [{ p: "Bachotage", x: "Parfait, je ramène les sujets et ma peur panique." }, { p: "Rose des vents", x: "Merci, on va tester le parrainage dès la prochaine arrivée." }],
};
const REPONSES = ["Bien dit !", "Ah, enfin quelqu’un de raisonnable ici 😄", "Je plussoie.", "Raconte, on a tout notre temps."];
const SMILEYS = ["😀", "😄", "😂", "🙂", "😉", "😅", "😴", "🥱", "😎", "🤔", "🙃", "😬", "👍", "👏", "🙏", "💪", "❤️", "🎉", "☕", "🍵", "🥐", "🍰", "🌙", "🚒"];

const SIGNALEMENTS = [
  { id: 1, p: "Carabin masqué", salon: "Formation et pratiques professionnelles", x: "[Extrait fictif] Hier, sur la commune de…, un patient de 54 ans…", motif: "Patient identifiable", par: "Boussole", t: "il y a 12 min" },
  { id: 2, p: "Promo express", salon: "Le café du SSSM", x: "Formation à moitié prix, cliquez vite sur mon lien !", motif: "Publicité ou spam", par: "Pimprenelle", t: "il y a 1 h" },
];
const MEMBRES = [
  { p: "Noctambule", m: "med", role: "Administrateur", etat: "Vérifié", vu: "En ligne" },
  { p: "Luciole", m: "inf", role: "Modérateur", etat: "Vérifié", vu: "En ligne" },
  { p: "Écoutille", m: "pha", role: "Modérateur", etat: "Vérifié", vu: "En ligne" },
  { p: "Première de cordée", m: "inf", role: "Modérateur", etat: "Vérifié", vu: "En ligne" },
  { p: "Docteur Sirocco", m: "med", role: "Membre", etat: "Vérifié", vu: "En ligne" },
  { p: "Galénique", m: "pha", role: "Membre", etat: "Vérifié", vu: "En ligne" },
  { p: "Bucéphale", m: "vet", role: "Membre", etat: "Vérifié", vu: "En ligne" },
  { p: "Tisane", m: "psy", role: "Membre", etat: "Vérifié", vu: "En ligne" },
  { p: "Carabin masqué", m: "med", role: "Membre", etat: "Vérifié", vu: "Il y a 10 min" },
  { p: "Promo express", m: "inf", role: "Membre", etat: "Suspendu", vu: "Il y a 1 h" },
  { p: "Faux gyrophare", m: "med", role: "Membre", etat: "Banni", vu: "Il y a 6 jours" },
];
const INVITATIONS = [
  { code: "CAS-7K2M-Q9", pour: "Groupe A", etat: "Utilisée", date: "26 déc." },
  { code: "CAS-4TRX-B3", pour: "Groupe A", etat: "En attente", date: "26 déc." },
  { code: "CAS-9WLD-H6", pour: "Groupe B", etat: "En attente", date: "27 déc." },
  { code: "CAS-2FNP-Z8", pour: "Groupe B", etat: "Expirée", date: "12 déc." },
];
/* Personnes connectées par heure, de 0 h à 23 h */
const HEURES = [11, 9, 7, 5, 4, 4, 5, 7, 8, 7, 6, 7, 10, 9, 7, 6, 7, 9, 12, 16, 21, 24, 22, 17];
const JOURNAL = [
  { t: "14:32", x: "Luciole a suspendu Promo express pour 24 h (spam)" },
  { t: "13:50", x: "Luciole a validé Ricochet (e-mail institutionnel)" },
  { t: "11:05", x: "Noctambule a créé 5 invitations" },
  { t: "Hier", x: "Première de cordée a supprimé un message (information opérationnelle)" },
];

/* Demandes d'accès. Domaines en .example : ils n'existent pas. */
const METHODES = { mail: "E-mail institutionnel", carte: "Carte professionnelle", parrain: "Parrainage" };
const DEMANDES = [
  { id: 1, p: "Mésange", m: "inf", methode: "mail", domaine: "sdis-a.example", t: "il y a 20 min" },
  { id: 2, p: "Contre-jour", m: "med", methode: "carte", t: "il y a 2 h" },
  { id: 3, p: "Petit Prince", m: "pha", methode: "parrain", parrain: "Galénique", t: "il y a 5 h" },
];
const DOMAINES = ["sdis-a.example", "sdis-b.example", "sdis-c.example"];
const WEBMAILS = ["gmail.com", "outlook.fr", "outlook.com", "hotmail.com", "hotmail.fr", "yahoo.fr", "yahoo.com", "orange.fr", "wanadoo.fr", "free.fr", "sfr.fr", "laposte.net", "icloud.com", "proton.me", "protonmail.com"];
