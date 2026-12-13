{
const C={"Médecin":"#9e0c24","Infirmier":"#0b5d63","Pharmacien":"#14263b","Psychologue":"#6a3d8f","Vétérinaire":"#8a5a12","Cadre de santé":"#2f6b2f"};
const S=[["medecins","Médecins",["Médecin"]],["infirmiers","Infirmiers et cadres de santé",["Infirmier","Cadre de santé"]],["pharmaciens","Pharmaciens",["Pharmacien"]],["psychologues","Psychologues",["Psychologue"]],["veterinaires","Vétérinaires",["Vétérinaire"]]];
const M=["janvier","février","mars","avril","mai","juin","juillet","août","septembre","octobre","novembre","décembre"];
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const fd=d=>{const[y,m,j]=d.split("-");return (+j===1?"1er":+j)+" "+M[+m-1]+" "+y};
const box=document.getElementById("emplois"),lim=+box.dataset.limit||0,chips=document.getElementById("chips-emploi");
const today=new Date().toISOString().slice(0,10);
const card=o=>`<article class="card job"><div class="when"><span class="tag" style="background:${C[o.metier]||"#14263b"}">${esc(o.metier)}</span> ${esc(o.departement)}</div><h3>${o.page?`<a href="${esc(o.page)}">${esc(o.intitule)}</a>`:esc(o.intitule)}</h3><p class="emp">${esc(o.employeur)}${o.lieu?" – "+esc(o.lieu):""}</p><p>${esc(o.details)}</p><ul class="dates">${o.limite?`<li><b>Candidature avant le</b> ${fd(o.limite)}</li>`:`<li><b>Date limite</b> : voir l’annonce</li>`}${o.prise?`<li><b>Prise de poste</b> ${fd(o.prise)}</li>`:""}</ul><a class="more" href="${esc(o.url)}" rel="noopener">Voir l’annonce →</a></article>`;
fetch("emplois.json",{cache:"no-cache"}).then(r=>r.json()).then(a=>{
 a=a.filter(o=>!o.limite||o.limite>=today);
 if(lim)a.sort((x,y)=>(y.publie||"").localeCompare(x.publie||""));else a.sort((x,y)=>(x.limite||"9999").localeCompare(y.limite||"9999"));
 const n=document.getElementById("nb-emplois");if(n)n.textContent=a.length;
 if(lim){box.innerHTML=a.slice(0,lim).map(card).join("")||"<p>Aucune offre en cours.</p>";return}
 box.innerHTML=S.map(([id,t,ms])=>{const l=a.filter(o=>ms.includes(o.metier));return `<section class="job-sec" id="${id}"><h2 class="section-title">${t} <span class="nb">${l.length}</span></h2>${l.length?`<div class="grid g2 actu-list">${l.map(card).join("")}</div>`:`<p class="none">Aucune offre en cours repérée cette semaine.</p>`}</section>`}).join("");
 if(chips)chips.innerHTML=S.map(([id,t,ms])=>`<a class="chip" href="#${id}">${t} (${a.filter(o=>ms.includes(o.metier)).length})</a>`).join("");
}).catch(()=>{});
}
