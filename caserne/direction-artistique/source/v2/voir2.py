import re,sys,json,glob
from playwright.sync_api import sync_playwright
FT="@font-face{font-family:Figtree;src:url(file:///tmp/f/node_modules/@fontsource-variable/figtree/files/figtree-latin-wght-normal.woff2);font-weight:300 900}"
SH="""<script>class DCLogic{constructor(p){this.props=p;this.state={}}setState(s){Object.assign(this.state,s);maj()}}
%s
const C=new Component({});function maj(){const V=C.renderVals();for(const e of document.querySelectorAll('[data-if]')){const on=!!V[e.dataset.if];if(e.style.display!==(on?'contents':'none'))e.style.display=on?'contents':'none'}for(const e of document.querySelectorAll('[data-cls]'))e.className=e.dataset.cls.replace(/\\{\\{(\\w+)\\}\\}/g,(m,k)=>V[k]);for(const e of document.querySelectorAll('[data-on]'))e.onclick=V[e.dataset.on]}maj()</script>"""
def local(f):
    s=open(f"/tmp/v2/project/{f}.dc.html").read(); js=s[s.index("class Component"):s.rindex("</script>")]; s=s[:s.index('<script type="text/x-dc"')]
    s=re.sub(r"<link rel=\"stylesheet\"[^>]*>",f"<style>{FT}</style>",s).replace('<script src="./support.js"></script>','').replace("<helmet>","").replace("</helmet>","")
    s=re.sub(r'<sc-if value="\{\{ (\w+) \}\}"[^>]*>',r'<div data-if="\1">',s).replace("</sc-if>","</div>"); s=re.sub(r'class="([^"]*\{\{[^"]*)"',r'data-cls="\1"',s); s=re.sub(r'onClick="\{\{(\w+)\}\}"',r'data-on="\1"',s)
    s=re.sub(r"\{IMG:(\w+)\}",r"file:///tmp/v2/img/\1.webp",s)+SH%js; open("/tmp/v2/v.html","w").write(s)
if __name__=="__main__":
    with sync_playwright() as p:
        b=p.chromium.launch(executable_path="/usr/bin/google-chrome")
        for f,t,w,h in json.load(open("/tmp/v2/boards.json")):
            if sys.argv[1:] and f not in sys.argv[1:]: continue
            local(f); g=b.new_page(viewport={"width":w,"height":h}); er=[]; g.on("pageerror",lambda e:er.append(str(e))); g.goto("file:///tmp/v2/v.html"); g.wait_for_timeout(900); g.screenshot(path=f"/tmp/v2/vue/{f}.png")
            x=g.evaluate("""()=>{const o=[],R={right:innerWidth,bottom:innerHeight};for(const e of document.querySelectorAll('.r *')){const r=e.getBoundingClientRect();if(!r.width||e.closest('svg')||e.closest('.vh'))continue;if(e.children.length===0&&e.textContent.trim()&&(r.right>R.right+1||r.bottom>R.bottom+1))o.push(e.textContent.slice(0,30));if(e.scrollWidth>e.clientWidth+2&&e.clientWidth&&getComputedStyle(e).overflow!=='hidden'&&getComputedStyle(e).display!='inline')o.push('L '+e.className+':'+e.textContent.slice(0,24))}for(const f of document.querySelectorAll('.fil'))if(f.clientHeight&&f.scrollHeight>f.clientHeight+1)o.push('FIL');return o}""")
            if x or er: print(f,x[:6],er)
