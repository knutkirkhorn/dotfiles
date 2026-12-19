#!/usr/bin/env bun
import {mkdir, readdir, readFile, writeFile} from 'node:fs/promises';
import {homedir} from 'node:os';
import {join} from 'node:path';
import process from 'node:process';

const rulesDirectory = join(import.meta.dir, '..', '.cursor', 'rules');
const start = '<!-- dotfiles:begin generated Cursor rules -->';
const end = '<!-- dotfiles:end generated Cursor rules -->';

export function renderRule(name: string, source: string): string {
	const text = source.trim().replaceAll('\r\n', '\n');
	if (!text.startsWith('---\n')) return text;

	const boundary = text.indexOf('\n---\n');
	if (boundary === -1) throw new Error(`Invalid frontmatter in ${name}`);

	const metadata = text.slice(4, boundary);
	const body = text.slice(boundary + 5).trim();
	if (/^alwaysApply:\s*true\s*$/m.test(metadata)) return body;

	// Cursor accepts unquoted globs like *.ts,*.js that are not valid YAML
	const globs = /^globs:[ \t]*(.+)$/m
		.exec(metadata)?.[1]
		.trim()
		.replace(/^(['"])(.*)\1$/, '$2');
	if (globs) return `Apply only to files matching \`${globs}\`:\n\n${body}`;

	const description = /^description:[ \t]*(.+)$/m.exec(metadata)?.[1].trim();
	if (description)
		return `Apply only in this context: ${description}\n\n${body}`;

	throw new Error(`Missing scope for conditional rule ${name}`);
}

export function updateInstructions(existing: string, rules: string): string {
	const block = `${start}\n\n${rules}\n\n${end}`;
	const first = existing.indexOf(start);
	const last = existing.indexOf(end);
	if (first === -1 && last === -1) {
		return existing ? `${existing}\n\n${block}\n` : `${block}\n`;
	}

	if (
		first === -1 ||
		last < first ||
		first !== existing.lastIndexOf(start) ||
		last !== existing.lastIndexOf(end)
	) {
		throw new Error(
			'Invalid dotfiles markers in AGENTS.md; leaving it unchanged',
		);
	}

	return existing.slice(0, first) + block + existing.slice(last + end.length);
}

export async function generateAgents(codexHome: string): Promise<void> {
	const names = (await readdir(rulesDirectory))
		.filter(name => name.endsWith('.mdc') && name !== 'dotfiles.mdc')
		.sort();
	const rules = await Promise.all(
		names.map(async name =>
			renderRule(name, await readFile(join(rulesDirectory, name), 'utf8')),
		),
	);

	const destination = join(codexHome, 'AGENTS.md');
	let existing = '';
	try {
		existing = await readFile(destination, 'utf8');
	} catch (error) {
		if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error;
	}
	const updated = updateInstructions(existing, rules.join('\n\n---\n\n'));
	if (existing === updated) return;

	await mkdir(codexHome, {recursive: true});
	await writeFile(destination, updated);
}

async function main() {
	const codexHome = process.env.CODEX_HOME || join(homedir(), '.codex');
	await generateAgents(codexHome);
	console.log(`Synced ${join(codexHome, 'AGENTS.md')}`);
}

if (import.meta.main) {
	try {
		await main();
	} catch (error) {
		console.error(error);
		process.exit(1);
	}
}
