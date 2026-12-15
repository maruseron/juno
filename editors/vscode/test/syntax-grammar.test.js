const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');

const root = path.join(__dirname, '..');
const grammar = JSON.parse(fs.readFileSync(path.join(root, 'syntaxes', 'juno.tmLanguage.json'), 'utf8'));
const config = JSON.parse(fs.readFileSync(path.join(root, 'language-configuration.json'), 'utf8'));
const manifest = JSON.parse(fs.readFileSync(path.join(root, 'package.json'), 'utf8'));

const topIncludes = grammar.patterns.map(pattern => pattern.include);
const declarations = grammar.repository.declarations.patterns;
const findDeclaration = keyword => declarations.find(pattern => pattern.match.includes(`(${keyword})`));
const keywords = grammar.repository.keywords;
const constants = grammar.repository.constants;
const types = grammar.repository.types.patterns;
const builtins = grammar.repository.builtins;
const operators = grammar.repository.operators;
const punctuation = grammar.repository.punctuation.patterns;

test('contributes the Juno language, grammar, and configuration', () => {
  const language = manifest.contributes.languages.find(entry => entry.id === 'juno');
  assert.ok(language);
  assert.deepEqual(language.extensions, ['.juno']);
  assert.equal(language.configuration, './language-configuration.json');

  const syntax = manifest.contributes.grammars.find(entry => entry.language === 'juno');
  assert.ok(syntax);
  assert.equal(syntax.scopeName, 'source.juno');
  assert.equal(syntax.path, './syntaxes/juno.tmLanguage.json');
  assert.equal(grammar.scopeName, 'source.juno');
  assert.equal(config.comments.lineComment, '--');
  assert.equal(config.comments.blockComment, undefined);
});

test('highlights comments and strings before keywords and operators', () => {
  assert.ok(topIncludes.indexOf('#comments') < topIncludes.indexOf('#strings'));
  assert.ok(topIncludes.indexOf('#strings') < topIncludes.indexOf('#keywords'));
  assert.ok(topIncludes.indexOf('#comments') < topIncludes.indexOf('#operators'));
  assert.equal(grammar.repository.comments.begin, '--');
  assert.equal(grammar.repository.comments.end, '$');
});

test('highlights escape sequences inside strings', () => {
  const escapes = grammar.repository.strings.patterns;
  const simple = new RegExp(escapes.find(pattern => pattern.name === 'constant.character.escape.juno').match, 'g');
  const unicode = new RegExp(escapes.find(pattern => pattern.name === 'constant.character.escape.unicode.juno').match);

  assert.deepEqual(
    Array.from('\\n\\r\\t\\\\\\"'.matchAll(simple), match => match[0]),
    ['\\n', '\\r', '\\t', '\\\\', '\\"']
  );
  assert.equal(simple.test('\\q'), false);
  assert.ok(unicode.test('\\u{1F600}'));
  assert.equal(unicode.test('\\u1F600'), false);
});

test('highlights hard keywords and language constants', () => {
  const keywordMatcher = new RegExp(keywords.match);
  for (const word of [
    'script', 'param', 'def', 'and', 'or', 'not', 'is',
    'if', 'then', 'else', 'let', 'in', 'match'
  ]) {
    assert.ok(keywordMatcher.test(` ${word} `), `keyword ${word}`);
  }
  assert.equal(keywordMatcher.test(' files '), false);

  const constantMatcher = new RegExp(constants.match);
  for (const word of ['true', 'false', 'Some', 'None', 'Ok', 'Err']) {
    assert.ok(constantMatcher.test(` ${word} `), `constant ${word}`);
  }
  assert.equal(constantMatcher.test(' Somewhere '), false);
});

test('highlights script, def, param, and let declarations', () => {
  const script = findDeclaration('script');
  assert.ok(script);
  const scriptMatch = new RegExp(script.match).exec('script clean_logs "Delete logs"');
  assert.equal(scriptMatch[1], 'script');
  assert.equal(scriptMatch[3], 'clean_logs');
  assert.equal(script.captures['1'].name, 'keyword.declaration.script.juno');
  assert.equal(script.captures['3'].name, 'entity.name.function.juno');

  const def = findDeclaration('def');
  assert.ok(def);
  const defMatch = new RegExp(def.match).exec('def stale(f: File) -> Bool = true');
  assert.equal(defMatch[1], 'def');
  assert.equal(defMatch[3], 'stale');

  const param = findDeclaration('param');
  assert.ok(param);
  const paramMatch = new RegExp(param.match).exec('param days: Int = 30');
  assert.equal(paramMatch[1], 'param');
  assert.equal(paramMatch[3], 'days');
  assert.equal(param.captures['3'].name, 'variable.parameter.juno');

  const letPattern = findDeclaration('let');
  assert.ok(letPattern);
  const letMatch = new RegExp(letPattern.match).exec('let header = "x"');
  assert.equal(letMatch[1], 'let');
  assert.equal(letMatch[3], 'header');
});

test('highlights numbers and does not treat duration fields as floats', () => {
  const float = new RegExp(grammar.repository.numbers.patterns[0].match);
  const integer = new RegExp(grammar.repository.numbers.patterns[1].match);

  assert.ok(float.test('2.5'));
  assert.ok(float.test('1_000.25'));
  assert.equal(float.test('2.days'), false);
  assert.ok(integer.test('30'));
  assert.ok(integer.test('1_000'));
  assert.ok(integer.test('2.days'));
  assert.equal(integer.test('days'), false);
});

test('highlights built-in steps and built-in types', () => {
  const builtinMatcher = new RegExp(builtins.match);
  for (const step of [
    'files', 'stat', 'read', 'write', 'copy', 'move', 'delete',
    'now', 'map', 'filter', 'fold'
  ]) {
    assert.ok(builtinMatcher.test(` ${step} `), `builtin ${step}`);
  }
  assert.equal(builtinMatcher.test(' reader '), false);

  const builtinTypes = new RegExp(types[0].match);
  for (const type of [
    'Int', 'Float', 'Str', 'Bool', 'Unit', 'Path', 'Time', 'Duration',
    'File', 'FileKind', 'List', 'Option', 'Result', 'FsError'
  ]) {
    assert.ok(builtinTypes.test(` ${type} `), `type ${type}`);
  }

  const namedTypes = new RegExp(types[1].match);
  assert.ok(namedTypes.test(' MyRecord '));
  assert.equal(namedTypes.test(' lower '), false);
});

test('highlights functions calls after a dot and plain calls', () => {
  const call = new RegExp(grammar.repository['function-calls'].match, 'g');
  assert.deepEqual(
    Array.from('firstLine(f) and text.trim()'.matchAll(call), match => match[0]),
    ['firstLine', 'trim']
  );
  assert.equal(call.test('3'), false);
});

test('highlights multi-character operators as one token', () => {
  const matcher = new RegExp(operators.match, 'g');
  const tokens = source => Array.from(source.matchAll(matcher), match => match[0]);

  assert.deepEqual(
    tokens('a |> f and x -> y == z != w <= v >= u'),
    ['|>', '->', '==', '!=', '<=', '>=']
  );
  assert.ok(tokens('\\f -> f.size').includes('\\'));
  assert.ok(tokens('x: Path').includes(':'));
});

test('highlights brackets and separators as punctuation', () => {
  const groups = new RegExp(punctuation[0].match);
  const separators = new RegExp(punctuation[1].match);

  assert.ok(groups.test('{'));
  assert.ok(groups.test('('));
  assert.ok(groups.test('['));
  assert.ok(separators.test(','));
  assert.ok(separators.test('.'));
  assert.equal(separators.test(';'), false);
});
