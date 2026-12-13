'use strict';
const test=require('node:test'),assert=require('node:assert/strict');
const {React,createHarness,mount,unmount}=require('./ux-component-harness.cjs');
const host=name=>props=>React.createElement(name,props,props.children);
const h=createHarness({
 'react-native-gesture-handler/ReanimatedSwipeable':{__esModule:true,default:host('Swipeable'),SwipeDirection:{RIGHT:'right',LEFT:'left'}},
 'src/ui/system/motion.ts':{useReducedMotion:()=>false},
 'src/ui/media/ContextPhotos.tsx':{ProfilePhoto:host('ProfilePhoto')},
});
const {ApplicationSwipeCard}=h.load('src/ui/agreements/ApplicationSwipeCard.tsx');
const candidate=(stanje,mozeIzabrati)=>({ime:'Radnik',inicijali:'R',radnikProfilId:null,cena:{prikaz:'1.000 RSD'},
 osnovaCene:'TOTAL',pokrivaMesta:2,preostaloMesta:mozeIzabrati?2:1,ocenaTekst:'—',napomena:'',stanje,mozeIzabrati});

test('after capacity changes, nonselectable offers remain inspectable but never promise acceptance',async()=>{
 for(const [state,canSelect] of [['OVERFILL',false],['STALE',false],['SELECTABLE',false]]){
  let inspected=0;
  const r=await mount(ApplicationSwipeCard,{candidate:candidate(state,canSelect),busy:false,error:null,
   onAccept:()=>{inspected++;},onDecline:()=>{}});
  try{
   const swipe=r.root.findByType('Swipeable');
   const row=r.root.findAllByType('View').find(node=>node.props.accessibilityLabel?.startsWith('Prijava:'));
   assert.equal(swipe.props.renderLeftActions,undefined,state);
   assert.deepEqual(row.props.accessibilityActions.map(action=>action.name),['decline'],state);
   swipe.props.onSwipeableOpen('right');
   assert.equal(inspected,0,'right swipe cannot claim an unavailable choice');
   const inspect=r.root.findAllByType('Press').find(node=>node.props.accessibilityLabel==='Pogledajte prijavu: Radnik');
   assert.ok(inspect,state);
   inspect.props.onPress();
   assert.equal(inspected,1,'the offer can still be opened for inspection');
  }finally{await unmount(r);}
 }
});

test('a currently selectable offer retains the confirmed-choice entry points',async()=>{
 let opened=0;
 const r=await mount(ApplicationSwipeCard,{candidate:candidate('SELECTABLE',true),busy:false,error:null,
  onAccept:()=>{opened++;},onDecline:()=>{}});
 try{
  const swipe=r.root.findByType('Swipeable');
  const row=r.root.findAllByType('View').find(node=>node.props.accessibilityLabel?.startsWith('Prijava:'));
  assert.equal(typeof swipe.props.renderLeftActions,'function');
  assert.deepEqual(row.props.accessibilityActions.map(action=>action.name),['accept','decline']);
  swipe.props.onSwipeableOpen('right');
  assert.equal(opened,1);
  assert.ok(r.root.findAllByType('Press').some(node=>node.props.accessibilityLabel==='Prihvatite prijavu: Radnik'));
 }finally{await unmount(r);}
});
