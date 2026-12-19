import {
	existsSync,
	mkdirSync,
	mkdtempSync,
	readFileSync,
	rmSync,
	symlinkSync,
	writeFileSync,
} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {afterEach, beforeEach, expect, test} from 'bun:test';
import {extrasDirectory, syncAgents} from './sync-agents';

let root: string;
let home: string;
let repo: string;
let extras: string;
const mcp = '.cursor/mcp.json';
const rule = '.cursor/rules/example.mdc';
const skill = '.agents/skills/demo/example.png';
function put(dir: string, relative: string, data: string | Buffer) {
	const file = join(dir, relative);
	mkdirSync(dirname(file), {recursive: true});
	writeFileSync(file, data);
}
const read = (relative: string) => readFileSync(join(home, relative), 'utf8');

beforeEach(() => {
	root = mkdtempSync(join(tmpdir(), 'agent sync '));
	home = join(root, 'home');
	repo = join(root, 'repo');
	extras = join(root, 'extras');
	put(repo, 'scripts/agent-files.txt', [mcp, rule, '.agents'].join('\n'));
	put(repo, mcp, 'initial');
	put(repo, rule, 'public');
	put(repo, skill, Buffer.from([0, 255, 128]));
	put(repo, '.cursor/rules/project.mdc', 'excluded');
});
afterEach(() => rmSync(root, {recursive: true, force: true}));

test('checks the real manifest without writing', () => {
	expect(syncAgents(resolve(import.meta.dir, '..'), home, true)).toBe(false);
	expect(existsSync(home)).toBe(false);
});

test('overlays private files before comparing and preserves unrelated files', () => {
	put(home, '.cursor/local', 'keep');
	put(extras, rule, 'override');
	put(extras, '.agents/private', 'extra');
	expect(syncAgents(repo, home, false, extras)).toBe(true);
	expect(read(rule)).toBe('override');
	expect(read('.agents/private')).toBe('extra');
	expect(read('.cursor/local')).toBe('keep');
	expect(existsSync(join(home, '.cursor/rules/project.mdc'))).toBe(false);
	expect(readFileSync(join(home, skill))).toEqual(Buffer.from([0, 255, 128]));
	expect(syncAgents(repo, home, true, extras)).toBe(true);
	put(repo, mcp, 'upstream');
	expect(syncAgents(repo, home, true, extras)).toBe(false);
	expect(read(mcp)).toBe('initial');
	syncAgents(repo, home, false, extras);
	expect(read(mcp)).toBe('upstream');
});

test('protects pre-existing differences and later edits before writing any copies', () => {
	put(home, rule, 'local');
	expect(() => syncAgents(repo, home, false)).toThrow('Local changes');
	expect(existsSync(join(home, mcp))).toBe(false);
	put(home, rule, 'public');
	syncAgents(repo, home, false);
	put(home, rule, 'edited');
	put(repo, mcp, 'new');
	expect(() => syncAgents(repo, home, false)).toThrow('Local changes');
	expect(read(mcp)).toBe('initial');
	expect(read(rule)).toBe('edited');
});

test('keeps unrelated CLI settings and disables attribution', () => {
	const file = '.cursor/cli-config.json';
	put(home, file, '{"other":1}');
	syncAgents(repo, home, false);
	expect(JSON.parse(read(file))).toEqual({
		other: 1,
		attribution: {attributeCommitsToAgent: false, attributePRsToAgent: false},
	});
	expect(syncAgents(repo, home, true)).toBe(true);
});

test('resolves a quoted extras directory without loading other env vars', () => {
	const original = process.env.AGENT_EXTRAS_SOURCE;
	delete process.env.AGENT_EXTRAS_SOURCE;
	try {
		mkdirSync(extras);
		put(
			repo,
			'.env',
			`AGENT_EXTRAS_SOURCE="${extras}"\r\nEXAMPLE_SYNC_SECRET=hidden`,
		);
		expect(extrasDirectory(repo, home)).toBe(extras);
		expect(process.env.EXAMPLE_SYNC_SECRET).toBeUndefined();
	} finally {
		if (original !== undefined) process.env.AGENT_EXTRAS_SOURCE = original;
	}
});

test('refuses to write through a linked directory', () => {
	mkdirSync(home);
	mkdirSync(extras);
	symlinkSync(extras, join(home, '.cursor'), 'junction');
	expect(() => syncAgents(repo, home, false)).toThrow('Unsafe directory');
	expect(existsSync(join(extras, 'mcp.json'))).toBe(false);
});

test.skipIf(process.platform === 'win32')(
	'only migrates the old agent link after preflight',
	() => {
		put(home, mcp, 'conflict');
		symlinkSync(join(repo, '.agents'), join(home, '.agents'));
		expect(() => syncAgents(repo, home, false)).toThrow('Local changes');
		put(home, mcp, 'initial');
		put(extras, skill, 'override');
		syncAgents(repo, home, false, extras);
		expect(read(skill)).toBe('override');
		expect(readFileSync(join(repo, skill))).toEqual(Buffer.from([0, 255, 128]));
	},
);
