#!/usr/bin/env python3
from pathlib import Path
import sys
src=Path(sys.argv[1])
root=src/"android/app/src/main"
java=root/"java/com/foliostudio/learn"
def edit(path,changes):
    s=path.read_text(encoding="utf-8")
    for old,new in changes:
        if s.count(old)!=1: raise ValueError("Unexpected Explorer anchor: "+old[:100])
        s=s.replace(old,new)
    path.write_text(s,encoding="utf-8")
edit(java/"MainActivity.java",[
('private static final int PICK=10,EXPORT=11;', 'private static final int PICK=10,EXPORT=11,ARCHIVE=12;'),
('private GitHubSync github;', 'private GitHubSync github; private ArchiveExplorer archive;'),
('github=new GitHubSync(this);root=', 'github=new GitHubSync(this);archive=new ArchiveExplorer(this);root='),
('case "getBackup": return GitHubSync.readFile(backup,GitHubSync.MAX_STATE);', '''case "getBackup": return GitHubSync.readFile(backup,GitHubSync.MAX_STATE);
        case "archiveChoose": runOnUiThread(()->chooseArchive());return true;
        case "archiveList": return archive.list();
        case "archiveEnter": return archive.enter(args.getString("token"));
        case "archiveUp": return archive.up();
        case "archiveRead": return archive.read(args.getString("token"));
        case "archiveCreate": return archive.create(args.getString("raw"));
        case "archiveForget": archive.forget();return true;'''),
('    private void js(String code)', '''    private void chooseArchive(){
        try{
            Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION|Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION|Intent.FLAG_GRANT_PREFIX_URI_PERMISSION);
            startActivityForResult(i,ARCHIVE);
        }catch(Exception e){js("window.folioNotice('Folder picker unavailable')");}
    }
    private void js(String code)'''),
('super.onActivityResult(r,c,data);if(r==PICK', '''super.onActivityResult(r,c,data);
        if(r==ARCHIVE){
            if(c==RESULT_OK&&data!=null&&data.getData()!=null){
                Uri chosen=data.getData();
                try{
                    int flags=data.getFlags()&(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                    getContentResolver().takePersistableUriPermission(chosen,flags);
                    disk.execute(()->{try{archive.setTree(chosen,true);js("window.folioArchiveChanged && window.folioArchiveChanged()");}catch(Exception e){js("window.folioNotice('Could not remember folder permission')");}});
                }catch(Exception e){js("window.folioNotice('Folder permission unavailable')");}
            }
            return;
        }
        if(r==PICK''')
])
edit(root/"assets/index.html",[
("p.append(crumb);let grid=el('div','cards')","p.append(crumb);if(mode==='book'&&native){let row=el('div','row');row.append(btn('Explorer',()=>openArchive(),'secondary'));p.append(row)}let grid=el('div','cards')"),
("function exportBackup(){", """let archiveBusy=false;
async function archiveAction(method,args={}){
  if(archiveBusy)return;
  archiveBusy=true;
  try{const data=await native.rpc(method,args);showArchive(data)}
  catch(e){notice(e.message)}
  finally{archiveBusy=false}
}
function openArchive(){if(native)archiveAction('archiveList')}
window.folioArchiveChanged=()=>openArchive();
function showArchive(data){
  modal('Explorer',d=>{
    const toolbar=el('div','row');
    toolbar.append(btn(data.selected?'Change folder':'Choose archive folder',()=>{d.close();native.rpc('archiveChoose',{}).catch(e=>notice(e.message))},'secondary'));
    if(data.selected){
      if(data.up)toolbar.append(btn('↑ Parent',()=>archiveAction('archiveUp'),'secondary'));
      toolbar.append(btn('Refresh',()=>archiveAction('archiveList'),'secondary'));
    }
    d.append(toolbar);
    if(!data.selected){d.append(el('p','muted','Choose a real folder on your phone. iBook remembers your permission.'));actions(d,btn('Close',()=>d.close()));return}
    d.append(el('h3','',data.name||'Archive'));
    if(data.writable){
      const controls=el('div','row');
      controls.append(btn('New iBook',()=>archiveNewBook(),'primary'),btn('Save shared/local book',()=>archivePlaceBook(),'secondary'));
      d.append(controls);
    }else d.append(el('p','muted','This folder is read-only.'));
    const list=el('div','menu');
    for(const item of data.items||[]){
      list.append(btn((item.folder?'▸  ':'▤  ')+item.name,()=>item.folder?archiveAction('archiveEnter',{token:item.token}):archiveImport(item),''));
    }
    if(!data.items?.length)list.append(el('p','muted','No folders or iBooks here.'));
    d.append(list);actions(d,btn('Forget folder',async()=>{try{await native.rpc('archiveForget',{});d.close()}catch(e){notice(e.message)}}),btn('Close',()=>d.close()));
  });
}
async function archiveCreateBook(book){
  if(archiveBusy)return;
  archiveBusy=true;
  try{
    validate({schema:1,books:[book]});
    const raw=JSON.stringify({format:'com.foliostudio.ibook.document',version:1,book},null,2);
    const listing=await native.rpc('archiveCreate',{raw});
    showArchive(listing);notice('iBook file created');
  }catch(e){notice(e.message)}finally{archiveBusy=false}
}
function archiveNewBook(){
  modal('New iBook',d=>{
    const title=field(d,'Book title');
    d.append(el('p','muted','Creates an empty .ibook in the current folder. Nothing is uploaded.'));
    actions(d,btn('Cancel',()=>openArchive()),btn('Create',()=>attempt(()=>archiveCreateBook({id:uid(),title:titleOK(title.value),chapters:[]})),'primary'));
  });
}
function archivePlaceBook(){
  modal('Save book in this folder',d=>{
    const list=el('div','menu');
    for(const b of state.lib.books)list.append(btn(b.title,()=>archiveCreateBook(b),''));
    d.append(list);actions(d,btn('Cancel',()=>openArchive()));
  });
}
async function archiveImport(item){
  if(archiveBusy)return;
  archiveBusy=true;
  try{
    const book=await native.rpc('archiveRead',{token:item.token});
    validate({schema:1,books:[book]});
    modal(book.title,d=>{
      d.append(el('p','muted','Import a separate editable copy into the app library. The original file is not changed. Direct editing of this external file is not yet available.'));
      actions(d,btn('Back',()=>openArchive()),btn('Import copy',()=>attempt(()=>{
        if(find(book.id))throw Error('This book ID already exists in the app library');
        const next=clone(state);next.lib.books.push(book);validate(next.lib);save(next);d.close();go(book.id);notice('iBook imported')
      }),'primary'));
    });
  }catch(e){notice(e.message)}finally{archiveBusy=false}
}
function exportBackup(){""")
])
edit(src/"android/app/build.gradle",[("versionCode 8; versionName '1.0.0'","versionCode 9; versionName '1.1.0'")])
print("Android SAF Explorer overlay applied")
