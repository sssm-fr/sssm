{
const C={"Concours":"#9e0c24","Congrès":"#14263b","Formation":"#0b5d63"};
const esc=s=>String(s).replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const box=document.getElementById("agenda"),lim=+box.dataset.limit||0;
const today=new Date().toISOString().slice(0,10);
const card=o=>`<article class="card job${o.partenaire?" partner":""}"><div class="when"><span class="tag" style="background:${C[o.type]||"#14263b"}">${esc(o.type)}</span>${o.partenaire?'<span class="tag sp">Partenaire</span>':""}</div><h3>${esc(o.titre)}</h3><p class="emp">${esc(o.quand)}</p>${o.lieu?`<p class="lieu">${esc(o.lieu)}</p>`:""}<p>${esc(o.details)}</p>${o.page?`<a class="more" href="${esc(o.page)}">Notre page dédiée →</a> `:""}<a class="more" href="${esc(o.url)}" rel="noopener">${o.partenaire?"Programme et inscription":"En savoir plus"} →</a></article>`;
const S=[["concours","Concours de la filière santé","Concours"],["congres","Congrès et journées","Congrès"],["formations","Formations","Formation"]];
fetch("agenda.json",{cache:"no-cache"}).then(r=>r.json()).then(a=>{
 a=a.filter(o=>!(o.fin||o.date)||(o.fin||o.date)>=today);
 const ord=(x,y)=>(y.partenaire?1:0)-(x.partenaire?1:0)||(x.date||"9999").localeCompare(y.date||"9999");
 if(lim){box.innerHTML=a.filter(o=>o.date).sort(ord).slice(0,lim).map(card).join("");return}
 box.innerHTML=S.map(([id,t,ty])=>{const l=a.filter(o=>o.type===ty).sort(ord);return `<section class="job-sec" id="${id}"><h2 class="section-title">${t} <span class="nb">${l.length}</span></h2>${l.length?`<div class="grid g2 actu-list">${l.map(card).join("")}</div>`:`<p class="none">Aucun rendez-vous annoncé pour l’instant.</p>`}</section>`}).join("");
}).catch(()=>{});
}
