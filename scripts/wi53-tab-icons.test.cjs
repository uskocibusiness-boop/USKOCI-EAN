'use strict';
// WI-53: exercise the real V29 tab component against lightweight native hosts.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path');
const React = require('react'), { act, create } = require('react-test-renderer');
const ts = require('typescript');
globalThis.IS_REACT_ACT_ENVIRONMENT = true;
const read = name => fs.readFileSync(path.join(__dirname, '..', name),'utf8');

function load(reduced) {
  const calls = [];
  const hosts = {
    'react-native': {
      View:'View', StyleSheet:{create:v=>v}, Easing:{bezier:()=>0},
      Animated: { View:'Marker', Value:class { constructor(n){this.n=n;} setValue(n){this.n=n;} },
        timing(value,config){return {start(){calls.push(config); value.setValue(config.toValue);},stop(){}};} },
    },
    './motion': {useReducedMotion:()=>reduced}, './FactArt':{FactArt:'FactArt'}, '../Text':{T:'Text'},
    './tokens': {sys:{navigation:{foreground:'green',muted:'gray',selected:'mint'},motion:{easeOut:[],toggle:175}}},
  };
  const mod={};
  const js=ts.transpileModule(read('src/ui/system/TabBarItem.tsx'),{fileName:'tabs.tsx',
    compilerOptions:{target:ts.ScriptTarget.ES2022,module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX}}).outputText;
  new Function('exports','require',js)(mod,k=>hosts[k]??require(k));
  return {...mod,calls};
}

for (const reduced of [true,false]) test('V29 tab art stays stable on selection, reduced motion '+reduced,async()=>{
  const tabs=load(reduced);
  for (const [kind,subject] of Object.entries({home:'home',map:'tasks',agreements:'agreements',chat:'chat'})) {
    const render=selected=>React.createElement(tabs.TabGlyph,{kind,selected});
    let view;
    await act(()=>{view=create(render(false));});
    const art=()=>view.root.findByType('FactArt').props;
    const first=art();
    assert.equal(first.kind,subject);
    assert.equal(first.cut,'art');
    assert.ok(first.size>=32 && first.size<=tabs.TAB_ICON);
    assert.equal(view.root.findByType('Marker').props.pointerEvents,'none');
    assert.equal(view.root.findByType('View').props.accessible,false);
    await act(()=>view.update(render(true)));
    assert.deepEqual(art(),first);
    assert.equal(view.root.findByType('Marker').props.style[1].opacity.n,1);
    await act(()=>view.unmount());
  }
  assert.equal(tabs.calls.length,reduced?0:4);
  assert.ok(tabs.calls.every(c=>c.useNativeDriver));
  assert.equal(tabs.tabBarHeight(17,tabs.TAB_BAR_PADDING),78);
  assert.equal(tabs.tabBarHeight(47,tabs.TAB_BAR_PADDING),108);
  assert.match(read('src/ui/system/Glyph.tsx'),/\bmap: MapTrifold\b/);
});
