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

async function readOptionalFile(path: string): Promise<string> {
	try {
		return await readFile(path, 'utf8');
	} catch (error) {
		if ((error as NodeJS.ErrnoException).code === 'ENOENT') return '';
		throw error;
	}
}

export function updateInstructions(
	existing: string,
	rules: string,
	previous = '',
): string {
	if (!existing) return `${rules}\n`;

	// Migrate files generated before the rules were tracked separately
	if (existing.includes(start) || existing.includes(end)) {
		const first = existing.indexOf(start);
		const last = existing.indexOf(end);
		if (
			first === -1 ||
			last < first ||
			first !== existing.lastIndexOf(start) ||
			last !== existing.lastIndexOf(end)
		) {
			throw new Error('Invalid dotfiles markers in the instructions file');
		}
		return existing.slice(0, first) + rules + existing.slice(last + end.length);
	}

	if (!previous)
		return existing.includes(rules) ? existing : `${existing}\n\n${rules}\n`;

	const first = existing.indexOf(previous);
	if (first === -1 && existing.includes(rules)) return existing;
	if (first === -1 || first !== existing.lastIndexOf(previous)) {
		throw new Error(
			'Cannot locate the previous rules uniquely in the instructions file. Leaving it unchanged',
		);
	}
	return (
		existing.slice(0, first) + rules + existing.slice(first + previous.length)
	);
}

async function syncInstructions(
	home: string,
	filename: string,
	snapshotName: string,
	rendered: string,
) {
	const destination = join(home, filename);
	const snapshot = join(home, snapshotName);
	const existing = await readOptionalFile(destination);
	const previous = await readOptionalFile(snapshot);
	const updated = updateInstructions(existing, rendered, previous);

	await mkdir(home, {recursive: true});
	if (existing !== updated) await writeFile(destination, updated);
	if (previous !== rendered) await writeFile(snapshot, rendered);
	console.log(`Synced ${destination}`);
}

export async function generateAgents(
	codexHome: string,
	claudeHome?: string,
): Promise<void> {
	const names = (await readdir(rulesDirectory))
		.filter(name => name.endsWith('.mdc') && name !== 'dotfiles.mdc')
		.sort();
	const rules = await Promise.all(
		names.map(async name =>
			renderRule(name, await readFile(join(rulesDirectory, name), 'utf8')),
		),
	);

	const rendered = rules.join('\n\n---\n\n');
	await syncInstructions(codexHome, 'AGENTS.md', '.dotfiles-agents', rendered);
	if (claudeHome) {
		await syncInstructions(
			claudeHome,
			'CLAUDE.md',
			'.dotfiles-claude',
			rendered,
		);
	}
}

async function main() {
	const codexHome = process.env.CODEX_HOME || join(homedir(), '.codex');
	const claudeHome = Bun.which('claude')
		? process.env.CLAUDE_CONFIG_DIR || join(homedir(), '.claude')
		: undefined;
	await generateAgents(codexHome, claudeHome);
}

if (import.meta.main) {
	try {
		await main();
	} catch (error) {
		console.error(error);
		process.exit(1);
	}
}
