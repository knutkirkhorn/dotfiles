import {createHash, randomUUID} from 'node:crypto';
import {
	lstatSync,
	mkdirSync,
	readdirSync,
	readFileSync,
	readlinkSync,
	renameSync,
	rmSync,
	statSync,
	unlinkSync,
	writeFileSync,
} from 'node:fs';
import {homedir} from 'node:os';
import {dirname, join, resolve, sep} from 'node:path';

const digest = (data: Buffer) =>
	createHash('sha256').update(data).digest('hex');
const info = (file: string) => lstatSync(file, {throwIfNoEntry: false});

export function extrasDirectory(repo: string, home: string) {
	const env = join(repo, '.env');
	const lines = info(env) ? readFileSync(env, 'utf8').split(/\r?\n/) : [];
	const source =
		process.env.AGENT_EXTRAS_SOURCE ||
		lines
			.findLast(line => line.startsWith('AGENT_EXTRAS_SOURCE='))
			?.slice('AGENT_EXTRAS_SOURCE='.length)
			.replace(/^["']|["']$/g, '');
	const folder = source
		? resolve(repo, source.replace(/^~(?=[\\/]|$)/, home))
		: join(home, '.config/dotfiles/agent-extras');
	if (!source && !info(folder)) return;
	if (!statSync(folder).isDirectory())
		throw new Error(`Invalid extras directory: ${folder}`);
	return folder;
}

function collect(files: Map<string, string>, root: string, relative: string) {
	const path = join(root, relative);
	const entry = lstatSync(path);
	if (entry.isDirectory()) {
		for (const name of readdirSync(path)) {
			collect(files, root, join(relative, name));
		}
	} else if (entry.isFile()) {
		files.set(relative, path);
	} else {
		throw new Error(`Expected a regular file or directory: ${path}`);
	}
}

// Replace individual files atomically, without writing through hard links.
function save(path: string, data: Buffer | string, mode = 0o600) {
	mkdirSync(dirname(path), {recursive: true});
	const temporary = path + '.' + randomUUID();
	try {
		writeFileSync(temporary, data, {flag: 'wx', mode});
		renameSync(temporary, path);
	} finally {
		rmSync(temporary, {force: true});
	}
}

function checkDestination(home: string, relative: string) {
	let parent = home;
	for (const part of relative.split(sep).slice(0, -1)) {
		parent = join(parent, part);
		const entry = info(parent);
		if (entry && !entry.isDirectory())
			throw new Error(`Unsafe directory: ${parent}`);
	}
	const path = join(home, relative);
	const entry = info(path);
	if (entry && !entry.isFile()) throw new Error(`Unsafe destination: ${path}`);
	return entry && readFileSync(path);
}

export function syncAgents(
	repo: string,
	home: string,
	check: boolean,
	extras?: string,
) {
	const files = new Map<string, string>();
	const manifest = readFileSync(join(repo, 'scripts/agent-files.txt'), 'utf8');
	for (const line of manifest.trim().split(/\r?\n/)) {
		if (
			!/^(\.agents|\.cursor)(\/[\w.-]+)*$/.test(line) ||
			line.split('/').includes('..')
		) {
			throw new Error(`Invalid managed path: ${line}`);
		}
		collect(files, repo, join(line));
	}
	if (extras) {
		for (const directory of ['.agents', '.cursor']) {
			if (info(join(extras, directory))) collect(files, extras, directory);
		}
	}

	// Older macOS installs linked the entire tree. Migrate only our own
	// link, after checking all other destinations for conflicts.
	const agents = join(home, '.agents');
	const migrate =
		info(agents)?.isSymbolicLink() &&
		readlinkSync(agents) === join(repo, '.agents');
	const state = join('.config', 'dotfiles', 'agent-hashes.json');
	const saved = checkDestination(home, state);
	const previous: Record<string, string> = saved
		? JSON.parse(saved.toString())
		: {};
	const hashes: Record<string, string> = {};
	const changes = new Map<string, Buffer>();
	const conflicts: string[] = [];
	const cli = join('.cursor', 'cli-config.json');
	const localCli = checkDestination(home, cli);
	const cliSource = files.get(cli);
	let config = cliSource ? readFileSync(cliSource) : localCli;
	if (config) {
		const settings = JSON.parse(config.toString());
		settings.attribution ??= {};
		if (
			settings.attribution.attributeCommitsToAgent !== false ||
			settings.attribution.attributePRsToAgent !== false
		) {
			settings.attribution.attributeCommitsToAgent = false;
			settings.attribution.attributePRsToAgent = false;
			const updated = Buffer.from(JSON.stringify(settings, null, 2) + '\n');
			// For an unmanaged CLI config, change only attribution and keep all local options.
			if (cliSource) config = updated;
			else changes.set(cli, updated);
		}
	}

	for (const [relative, source] of files) {
		const data = relative === cli && config ? config : readFileSync(source);
		const local =
			migrate && relative.startsWith('.agents' + sep)
				? undefined
				: checkDestination(home, relative);
		hashes[relative] = digest(data);
		if (local?.equals(data)) continue;
		if (local && digest(local) !== previous[relative]) {
			conflicts.push(relative);
		} else {
			changes.set(relative, data);
		}
	}
	for (const name of changes.keys())
		console.log(`${check ? 'Would update' : 'Pending'} ${name}`);
	if (conflicts.length) {
		throw new Error(
			`Local changes detected. Merge or move these files before syncing:\n${conflicts.join('\n')}`,
		);
	}
	if (check) return changes.size === 0;

	if (migrate) unlinkSync(agents);
	for (const [relative, data] of changes) {
		const source = files.get(relative);
		const executable = source && statSync(source).mode & 0o100;
		save(join(home, relative), data, executable ? 0o700 : 0o600);
	}
	const next = JSON.stringify(hashes, null, 2) + '\n';
	if (saved?.toString() !== next) save(join(home, state), next);
	return true;
}

if (import.meta.main) {
	const repo = resolve(import.meta.dir, '..');
	const home = homedir();
	const args = process.argv.slice(2);
	if (args.length && (args.length !== 1 || args[0] !== '--check'))
		throw new Error('Usage: sync-agents.ts [--check]');
	try {
		if (!syncAgents(repo, home, args.length === 1, extrasDirectory(repo, home)))
			process.exitCode = 1;
	} catch (error) {
		console.error(error instanceof Error ? error.message : error);
		process.exitCode = 1;
	}
}
