{
const C={"Médecin":"#9e0c24","Infirmier":"#0b5d63","Pharmacien":"#14263b","Psychologue":"#6a3d8f","Vétérinaire":"#8a5a12","Cadre de santé":"#2f6b2f"};
const M=["janvier","février","mars","avril","mai","juin","juillet","août","septembre","octobre","novembre","décembre"];
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const fd=d=>{const[y,m,j]=d.split("-");return (+j===1?"1er":+j)+" "+M[+m-1]+" "+y};
const box=document.getElementById("emplois"),lim=+box.dataset.limit||0,chips=document.getElementById("chips-emploi");
const today=new Date().toISOString().slice(0,10);
const card=o=>`<article class="card job"><div class="when"><span class="tag" style="background:${C[o.metier]||"#14263b"}">${esc(o.metier)}</span> ${esc(o.departement)}</div><h3>${esc(o.intitule)}</h3><p class="emp">${esc(o.employeur)}${o.lieu?" – "+esc(o.lieu):""}</p><p>${esc(o.details)}</p><ul class="dates">${o.limite?`<li><b>Candidature avant le</b> ${fd(o.limite)}</li>`:`<li><b>Date limite</b> : voir l’annonce</li>`}${o.prise?`<li><b>Prise de poste</b> ${fd(o.prise)}</li>`:""}</ul><a class="more" href="${esc(o.url)}" rel="noopener">Voir l’annonce →</a></article>`;
fetch("emplois.json",{cache:"no-cache"}).then(r=>r.json()).then(a=>{
 a=a.filter(o=>!o.limite||o.limite>=today);
 if(lim)a.sort((x,y)=>(y.publie||"").localeCompare(x.publie||""));else a.sort((x,y)=>(x.limite||"9999").localeCompare(y.limite||"9999"));
 const n=document.getElementById("nb-emplois");if(n)n.textContent=a.length;
 const draw=f=>{const l=a.filter(o=>!f||o.metier===f).slice(0,lim||999);box.innerHTML=l.map(card).join("")||"<p>Aucune offre en cours pour cette profession.</p>"};
 draw("");
 if(chips){const ms=[...new Set(a.map(o=>o.metier))];chips.innerHTML=["Toutes",...ms].map((t,i)=>`<button type="button" class="chip${i?"":" on"}" data-t="${i?t:""}">${t}</button>`).join("");chips.onclick=e=>{const b=e.target.closest(".chip");if(!b)return;chips.querySelectorAll(".chip").forEach(c=>c.classList.toggle("on",c===b));draw(b.dataset.t)}}
}).catch(()=>{});
}
