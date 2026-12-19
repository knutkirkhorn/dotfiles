import {mkdtemp, readFile, rm, writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {expect, test} from 'bun:test';
import {
	generateAgents,
	renderRule,
	updateInstructions,
} from './generate-agents';

test('strip Windows frontmatter without removing Markdown dividers', () => {
	const source =
		'---\r\nalwaysApply: true\r\n---\r\n\r\nFirst\r\n---\r\nSecond\r\n';
	expect(renderRule('example.mdc', source)).toBe('First\n---\nSecond');
});

test('reject malformed or unscoped conditional rules', () => {
	expect(() => renderRule('bad.mdc', '---\nalwaysApply: true\nBody')).toThrow(
		'bad.mdc',
	);
	expect(() =>
		renderRule('bad.mdc', '---\nalwaysApply: false\n---\nBody'),
	).toThrow('bad.mdc');
});

test('remove old comments and preserve surrounding instructions', () => {
	const original =
		'<!-- dotfiles:begin generated Cursor rules -->\n\nOld rule\n\n<!-- dotfiles:end generated Cursor rules -->';
	const updated = updateInstructions(
		`Personal notes\n${original}\nMore notes`,
		'New rule',
	);
	expect(updated).toBe('Personal notes\nNew rule\nMore notes');
	expect(() => updateInstructions(original + original, 'New rule')).toThrow(
		'markers',
	);
	expect(() => updateInstructions(original.slice(0, -5), 'New rule')).toThrow(
		'markers',
	);
});

test('replace only the previous rules, even when a rule is removed', () => {
	const original = updateInstructions('Personal notes', 'First\nSecond');
	expect(
		updateInstructions(`${original}More notes`, 'First', 'First\nSecond'),
	).toBe('Personal notes\n\nFirst\nMore notes');
	expect(() => updateInstructions('Edited', 'New', 'Old')).toThrow('unchanged');
	expect(() => updateInstructions('Old\nOld', 'New', 'Old')).toThrow(
		'unchanged',
	);
});

test('sync the global rules once, keeping file and task scopes', async () => {
	const directory = await mkdtemp(join(tmpdir(), 'dotfiles test-'));
	const home = join(directory, 'codex home');
	const destination = join(home, 'AGENTS.md');
	try {
		await generateAgents(home);
		const instructions = await readFile(destination, 'utf8');
		expect(instructions).not.toContain('<!--');
		expect(instructions).toContain('# Suggest a commit message');
		expect(instructions).toContain('# General Coding Practices');
		expect(instructions).toContain('# Pull and merge request titles');
		expect(instructions).toContain('matching `*.ts,*.js`');
		expect(instructions).toContain(
			'matching `**/{compose,docker-compose}.{yaml,yml}`',
		);
		expect(instructions).toContain('context: Working with Python');
		expect(instructions).not.toContain('alwaysApply:');
		expect(instructions).not.toContain('Dotfiles Workflow');

		const custom = `Personal notes\n${instructions}More notes`;
		await writeFile(destination, 'Personal notes\nOld rule\nMore notes');
		await writeFile(join(home, '.dotfiles-agents'), 'Old rule');
		await generateAgents(home);
		expect(await readFile(destination, 'utf8')).toBe(custom);
		await generateAgents(home);
		expect(await readFile(destination, 'utf8')).toBe(custom);
	} finally {
		await rm(directory, {recursive: true, force: true});
	}
});

test('sync Claude Code independently when enabled', async () => {
	const home = await mkdtemp(join(tmpdir(), 'dotfiles shared-'));
	const claude = join(home, 'CLAUDE.md');
	try {
		await generateAgents(home);
		expect(await Bun.file(claude).exists()).toBe(false);
		const rules = await readFile(join(home, 'AGENTS.md'), 'utf8');
		await writeFile(claude, 'Claude notes\nOld rules\n');
		await writeFile(join(home, '.dotfiles-claude'), 'Old rules');
		await generateAgents(home, home);
		await generateAgents(home, home);
		expect(await readFile(claude, 'utf8')).toBe(`Claude notes\n${rules}`);
		expect(await readFile(join(home, 'AGENTS.md'), 'utf8')).toBe(rules);
	} finally {
		await rm(home, {recursive: true, force: true});
	}
});
