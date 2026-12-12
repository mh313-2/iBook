function recursiveEntries(node){
  const out=[];
  function walk(n,parent=null,depth=0){
    out.push({id:n.id,title:n.title,type:depth===0?'book':n.kind==='container'?'chapter':'lesson',node:n,parent,refs:[]});
    for(const child of n.children||[])walk(child,n.id,depth+1);
  }walk(node);return out;
}
function recursiveGraph(node,open){
  return knowledgeGraph(node,recursiveEntries(node),open);
}
function recursivePreview(node,open){
  if(node.kind==='container'&&node.view?.kind!=='cards'&&(node.view?.kind==='graph'||node.children?.length))return recursiveGraph(node,open);
  if(node.kind==='document')return summaryCover(node);
  const panel=el('section','semantic-cover');panel.append(el('div','cover-kicker','FOLDER'),el('h3','',node.title),el('p','cover-summary',(node.children||[]).length+' items'));return panel;
}
