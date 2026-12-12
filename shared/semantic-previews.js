/* Safe data-only covers. No preview HTML, external assets or eval. */
function coverText(v,max){return typeof v==='string'&&v.trim()&&v.length<=max?v.trim():null}
function validCover(p){
  if(!p||p.kind!=='summary-cover'||!coverText(p.summary,1200))return false;
  const points=Array.isArray(p.keyPoints)&&p.keyPoints.length>0&&p.keyPoints.length<=6&&p.keyPoints.every(x=>coverText(x,240));
  const eq=!!coverText(p.keyEquation,600);
  const table=!!(p.table&&Array.isArray(p.table.columns)&&p.table.columns.length>=2&&p.table.columns.length<=5&&p.table.columns.every(x=>coverText(x,80))&&Array.isArray(p.table.rows)&&p.table.rows.length>0&&p.table.rows.length<=8&&p.table.rows.every(row=>Array.isArray(row)&&row.length===p.table.columns.length&&row.every(x=>coverText(x,160))));
  const plot=!!(p.plot&&coverText(p.plot.xLabel,60)&&coverText(p.plot.yLabel,60)&&Array.isArray(p.plot.points)&&p.plot.points.length>=2&&p.plot.points.length<=200&&p.plot.points.every(x=>Array.isArray(x)&&x.length===2&&x.every(n=>typeof n==='number'&&Number.isFinite(n)&&Math.abs(n)<=1e12))&&p.plot.points.some(x=>x[0]!==p.plot.points[0][0]));
  const diagram=!!(Array.isArray(p.steps)&&p.steps.length>=2&&p.steps.length<=6&&p.steps.every(x=>coverText(x,180)));
  return ({equation:eq,table,plot,diagram,'key-points':points,mixed:eq||points||table||plot||diagram})[p.mode]===true;
}
function previewKind(node,type){
  if(node?.view?.kind==='graph')return 'graph';
  if(type==='book'){
    const chapters=node?.chapters||[],count=chapters.reduce((n,c)=>n+(c.lessons||[]).length,0);
    if(chapters.length>1||count>1)return 'graph';
    if(count===1)return 'cover';
  }
  if(type==='chapter'&&(node?.lessons||[]).length>1)return 'graph';
  return type==='lesson'||type==='chapter'&&(node?.lessons||[]).length===1?'cover':'container';
}
function previewLesson(node,type){
  if(type==='lesson')return node;
  if(type==='chapter')return node.lessons?.[0];
  return node.chapters?.flatMap(c=>c.lessons||[])[0];
}
function coverPlot(p){
  const pts=p.points,xs=pts.map(v=>v[0]),ys=pts.map(v=>v[1]),minX=Math.min(...xs),maxX=Math.max(...xs),minY=Math.min(...ys),maxY=Math.max(...ys);
  const X=x=>36+250*(x-minX)/(maxX-minX||1),Y=y=>120-100*(y-minY)/(maxY-minY||1);
  const svg=svgNode('svg',{viewBox:'0 0 310 150',class:'semantic-plot',role:'img','aria-label':p.yLabel+' versus '+p.xLabel});
  svg.append(svgNode('path',{d:'M36 15V120H294',stroke:'currentColor',fill:'none','stroke-opacity':'.45'}),svgNode('polyline',{points:pts.map(([x,y])=>X(x)+','+Y(y)).join(' '),fill:'none',stroke:'var(--accent)','stroke-width':'2.2','stroke-linejoin':'round'}));
  for(const [x,y,text,anchor] of [[36,138,p.xLabel,'start'],[36,11,p.yLabel,'start'],[286,138,String(maxX),'end'],[31,120,String(minY),'end'],[31,22,String(maxY),'end']]){
    const label=svgNode('text',{x,y,'text-anchor':anchor,fill:'currentColor','font-size':'10'});label.textContent=text;svg.append(label);
  }return svg;
}
function summaryCover(lesson){
  const panel=el('section','semantic-cover'),p=lesson?.preview;
  if(!validCover(p)){
    panel.classList.add('cover-missing');
    panel.append(el('div','cover-kicker','LESSON'),el('h3','',lesson?.title||'Empty document'),el('p','cover-summary',lesson?'Summary cover not authored yet.':'Add a lesson to begin.'));
    return panel;
  }
  panel.append(el('div','cover-kicker','LESSON ESSENTIALS'));
  if((p.mode==='equation'||p.mode==='mixed')&&coverText(p.keyEquation,600))panel.append(el('div','cover-equation',p.keyEquation));
  if((p.mode==='plot'||p.mode==='mixed')&&validCover({...p,mode:'plot'}))panel.append(coverPlot(p.plot));
  if((p.mode==='table'||p.mode==='mixed')&&validCover({...p,mode:'table'})){
    const table=el('table','cover-table'),head=el('tr');for(const col of p.table.columns)head.append(el('th','',col));table.append(head);
    for(const row of p.table.rows){const tr=el('tr');for(const value of row)tr.append(el('td','',value));table.append(tr)}panel.append(table);
  }
  if((p.mode==='diagram'||p.mode==='mixed')&&validCover({...p,mode:'diagram'})){
    const flow=el('div','cover-flow');p.steps.forEach((v,i)=>{if(i)flow.append(el('span','cover-arrow','↓'));flow.append(el('div','cover-step',v))});panel.append(flow);
  }
  panel.append(el('p','cover-summary',p.summary));
  if((p.mode==='key-points'||p.mode==='mixed')&&validCover({...p,mode:'key-points'})){const ul=el('ul','cover-points');for(const text of p.keyPoints)ul.append(el('li','',text));panel.append(ul)}
  return panel;
}
function previewGraph(node,type,open){
  if(type==='book'){
    const entries=[{id:node.id,title:node.title,type:'book',node,refs:[]}];
    for(const c of node.chapters||[]){
      entries.push({id:c.id,title:c.title,type:'chapter',node:c,parent:node.id,refs:[]});
      for(const l of c.lessons||[])entries.push({id:l.id,title:l.title,type:'lesson',node:l,parent:c.id,refs:Array.isArray(l.refs)?l.refs:[]});
    }
    return knowledgeGraph(node,entries,open);
  }
  // Existing chapter folders use a direct-child radial graph. No invented grouping.
  const panel=el('section','graph-panel'),svg=svgNode('svg',{class:'graph-svg',viewBox:'-190 -155 380 310','aria-label':'Knowledge graph for '+node.title});
  const children=node.lessons||[],radius=Math.min(125,70+children.length*3);
  const positions=children.map((l,i)=>({l,x:radius*Math.cos(2*Math.PI*i/children.length-Math.PI/2),y:radius*Math.sin(2*Math.PI*i/children.length-Math.PI/2)}));
  for(const p of positions)svg.append(svgNode('line',{x1:0,y1:0,x2:p.x,y2:p.y,class:'graph-edge'}));
  svg.append(svgNode('circle',{r:7,fill:'var(--accent)'}));
  for(const p of positions){const g=svgNode('g',{class:'graph-node lesson',transform:'translate('+p.x+' '+p.y+')',role:'button',tabindex:'0','aria-label':'Open '+p.l.title});g.append(svgNode('circle',{r:4}));const t=svgNode('text',{'text-anchor':'middle',y:17});t.textContent=p.l.title.length>24?p.l.title.slice(0,23)+'…':p.l.title;g.append(t);g.addEventListener('click',()=>open({id:p.l.id,type:'lesson',node:p.l}));g.addEventListener('keydown',e=>{if(e.key==='Enter'||e.key===' '){e.preventDefault();open({id:p.l.id,type:'lesson',node:p.l})}});svg.append(g)}
  panel.append(svg);return panel;
}
function semanticNodeCard(node,type,row,open,entries){
  const kind=previewKind(node,type);
  const group=el('article','book-graph semantic-card');
  if(kind==='graph'){
    if(type==='book'&&entries)group.append(knowledgeGraph(node,entries,open));
    else group.append(previewGraph(node,type,open));
  }else if(kind==='cover')group.append(summaryCover(previewLesson(node,type)));
  else{const panel=el('section','semantic-cover cover-missing');panel.append(el('div','cover-kicker','CONTAINER'),el('h3','',node.title),el('p','cover-summary','No lessons yet'));group.append(panel)}
  group.append(row);return group;
}
if(typeof module!=='undefined'&&module.exports)module.exports={validCover,previewKind};
