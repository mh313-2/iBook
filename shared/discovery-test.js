const assert=require('node:assert/strict');
const fs=require('node:fs'),vm=require('node:vm');
const {mergeDiscovery}=require('./unified-library.js');
const local={id:'local',title:'Real file',path:'Books/Real.ibook',token:'a'};
assert.deepEqual(mergeDiscovery([local],{selected:true,complete:false,files:[]},true),[local]);
assert.deepEqual(mergeDiscovery([local],{selected:true,complete:true,files:[]},true),[]);
assert.deepEqual(mergeDiscovery([local],{selected:true,complete:false,files:[]},false),[]);
assert.deepEqual(mergeDiscovery([local],{selected:false,complete:true,files:[]},true),[]);
let safe=false,renders=0,requests=0;
const note={textContent:'',hidden:false},button={disabled:false};
const context=vm.createContext({
  console,document:{hidden:false,activeElement:null,querySelector:()=>button},
  $:id=>id==='unifiedDiscoveryNote'?note:{hidden:id!=='archiveScreen'||safe,open:false},
  native:{rpc:async()=>{requests++;return {selected:true,complete:true,archiveKey:'root',files:[local]}}},
  tab:'library',bookId:null,render:()=>{renders++},setTimeout
});
vm.runInContext(fs.readFileSync(require.resolve('./unified-library.js'),'utf8'),context);
(async()=>{
  await vm.runInContext('refreshUnifiedLibrary()',context);
  assert.equal(renders,0);
  assert.equal(vm.runInContext('unifiedPending',context),true);
  safe=true;vm.runInContext('flushUnifiedLibrary()',context);
  assert.equal(renders,1);assert.equal(vm.runInContext('unifiedPending',context),false);
  await vm.runInContext('refreshUnifiedLibrary()',context);
  assert.equal(renders,1);
  assert.equal(requests,2);
  assert.equal(vm.runInContext('unifiedFiles.length',context),1);
  console.log('PASS: deferred archive presentation, identical scan retry, partial result retention and root isolation');
})().catch(error=>{console.error(error);process.exitCode=1});
