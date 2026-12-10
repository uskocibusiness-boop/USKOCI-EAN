'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require('typescript');
const source = fs.readFileSync(path.join(__dirname, '../src/ui/auth/AuthFormStep.tsx'), 'utf8');
const compiled = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, jsx: ts.JsxEmit.ReactJSX, target: ts.ScriptTarget.ES2020 }, reportDiagnostics: true });
assert.deepEqual(compiled.diagnostics, []);
const leaf = name => Object.defineProperty(() => null, 'name', { value: name });
const jsx = (type, props) => ({type, props});
let selected = null;
const mock = new Proxy({}, { get: (_, key) => key === 'sys' ? {space:{},radius:{},color:{}} : key === 'layout' ? {} : key === 'authCopy' ? {signUp:'Napravite nalog',signInWay:'Prijava',signIn:'Prijavite se'} : leaf(key) });
const exportsObject = {};
vm.runInNewContext(compiled.outputText, { exports: exportsObject, require: id => id === 'react/jsx-runtime' ? {jsx,jsxs:jsx,Fragment:leaf('Fragment')} : id === 'react' ? {useState: () => [selected, next => { selected=next; }]} : id === 'react-native' ? {StyleSheet:{create:x=>x},View:leaf('View')} : mock });
const {AuthFormFooter, SignupLegalPreview} = exportsObject;
function nodes(value) {
  if (Array.isArray(value)) return value.flatMap(nodes);
  if (!value || typeof value !== 'object' || !value.props) return [];
  return [value, ...nodes(value.props.children)];
}
const modal = tree => tree.find(x => x.type.name === 'PublicLegalModal');
const link = (tree, title) => tree.find(x => x.props.title === title);
test('preview appears only on signup; existing submit action remains owned by auth', () => {
  const onSubmit = () => {};
  for (const way of ['LOGIN','SIGNUP']) {
    const tree = nodes(AuthFormFooter({way,busy:false,onSubmit}));
    assert.equal(tree.filter(x => x.type === SignupLegalPreview).length, way === 'SIGNUP' ? 1 : 0);
    assert.equal(tree.find(x => x.type.name === 'PrimaryButton').props.onPress, onSubmit);
  }
});
test('both existing public document choices open and close without an acceptance action', () => {
  selected=null;
  for (const [title,kind] of [['Uslovi korišćenja','TERMS'],['Politika privatnosti','PRIVACY']]) {
    const tree=nodes(SignupLegalPreview({busy:false}));
    assert.equal(modal(tree).props.kind,null);
    link(tree,title).props.onPress();
    const opened=modal(nodes(SignupLegalPreview({busy:false})));
    assert.equal(opened.props.kind,kind);
    assert.deepEqual(Object.keys(opened.props).sort(),['kind','onClose']);
    opened.props.onClose();
    assert.equal(selected,null);
  }
});
test('busy signup cannot open a new legal sheet even if a stale press reaches its handler', () => {
  selected=null;
  const tree=nodes(SignupLegalPreview({busy:true}));
  for (const title of ['Uslovi korišćenja','Politika privatnosti']) {
    const button=link(tree,title); assert.equal(button.props.disabled,true); button.props.onPress();
  }
  assert.equal(selected,null);
});
