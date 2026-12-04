#!/usr/bin/env bun
import {readFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import process from 'node:process';

const NPM_REGISTRY_URL = 'https://registry.npmjs.org';
const NON_REGISTRY_SPEC_PATTERN =
	/^(?:workspace|file|link|git|git\+\w+|github|https?):|^[\w.-]+\/[\w.-]+$/;
const MS_PER_YEAR = 365.25 * 24 * 60 * 60 * 1000;

interface PackageJson {
	dependencies?: Record<string, string>;
	devDependencies?: Record<string, string>;
}

interface Packument {
	'dist-tags'?: Record<string, string>;
	time?: Record<string, string>;
	versions?: Record<string, {deprecated?: string}>;
}

interface PackageStatus {
	name: string;
	latest?: string;
	lastPublish?: string;
	yearsSincePublish?: number;
	deprecated?: string;
	error?: string;
}

async function readDependencyNames(packageJsonPath: string): Promise<string[]> {
	const packageJson = JSON.parse(
		await readFile(packageJsonPath, 'utf8'),
	) as PackageJson;
	const dependencies = {
		...packageJson.dependencies,
		...packageJson.devDependencies,
	};

	return Object.entries(dependencies)
		.filter(([, spec]) => !NON_REGISTRY_SPEC_PATTERN.test(spec))
		.map(([name]) => name);
}

async function getPackageStatus(name: string): Promise<PackageStatus> {
	const response = await fetch(`${NPM_REGISTRY_URL}/${name}`);
	if (!response.ok) return {name, error: `HTTP ${response.status}`};

	const packument = (await response.json()) as Packument;
	const latest = packument['dist-tags']?.latest;
	if (!latest) return {name, error: 'No latest version'};

	const publishedAt = packument.time?.[latest];

	return {
		name,
		latest,
		lastPublish: publishedAt?.slice(0, 10),
		yearsSincePublish: publishedAt
			? Math.round(
					((Date.now() - new Date(publishedAt).getTime()) / MS_PER_YEAR) * 10,
				) / 10
			: undefined,
		deprecated: packument.versions?.[latest]?.deprecated ?? '',
	};
}

async function main(): Promise<void> {
	const packageJsonPath = resolve(process.argv[2] ?? 'package.json');
	const names = await readDependencyNames(packageJsonPath);

	if (names.length === 0) {
		console.log(`No registry dependencies found in ${packageJsonPath}`);
		return;
	}

	const statuses = await Promise.all(
		names.map(async name => {
			try {
				return await getPackageStatus(name);
			} catch (error) {
				return {name, error: String(error)};
			}
		}),
	);

	statuses.sort((a, b) =>
		(a.lastPublish ?? '').localeCompare(b.lastPublish ?? ''),
	);
	console.table(statuses);
}

await main();
