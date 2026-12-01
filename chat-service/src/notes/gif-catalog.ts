import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { NotFoundException } from '@nestjs/common';

export interface PresetGif {
  readonly id: string;
  readonly title: string;
  readonly url: string;
  readonly tags: readonly string[];
}

const GIFS_DIR = fileURLToPath(new URL('../../public/gifs', import.meta.url));
const CATALOG: readonly PresetGif[] = Object.freeze(
  (JSON.parse(readFileSync(join(GIFS_DIR, 'catalog.json'), 'utf8')) as PresetGif[]).map(item =>
    Object.freeze({
      id: item.id,
      title: item.title,
      url: `/chat/gifs/${item.id}.gif`,
      tags: Object.freeze([...item.tags]),
    }),
  ),
);

const BY_ID = new Map<string, PresetGif>(CATALOG.map(item => [item.id, item]));
const BY_FILE = new Map<string, Buffer>();

export function foldSearchText(value: string): string {
  return value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'd')
    .toLowerCase()
    .trim();
}

export function listPresetGifs(query?: string): readonly PresetGif[] {
  const normalized = query ? foldSearchText(query) : '';
  if (!normalized) return CATALOG;
  const tokens = normalized.split(/\s+/).filter(Boolean);
  return CATALOG.filter(item => {
    const haystack = [item.id, item.title, ...item.tags].map(foldSearchText).join(' ');
    return tokens.every(token => haystack.includes(token));
  });
}

export function normalizePresetGifUrl(raw?: string | null): string | null {
  if (raw === undefined || raw === null) return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  let pathPart = trimmed;
  if (/^https?:\/\//i.test(trimmed)) {
    try {
      const parsed = new URL(trimmed);
      if (parsed.search || parsed.hash || parsed.username || parsed.password) return null;
      pathPart = parsed.pathname;
    } catch {
      return null;
    }
  }
  const match = /^\/chat\/gifs\/([a-z0-9_-]{1,40})\.gif$/.exec(pathPart);
  if (!match) return null;
  const preset = BY_ID.get(match[1]!);
  return preset ? preset.url : null;
}

export function readPresetGifFile(filename: string): Buffer {
  const match = /^([a-z0-9_-]{1,40})\.gif$/.exec(filename);
  if (!match || !BY_ID.has(match[1]!)) {
    throw new NotFoundException('GIF not found');
  }
  const cached = BY_FILE.get(filename);
  if (cached) return cached;
  try {
    const bytes = readFileSync(join(GIFS_DIR, filename));
    BY_FILE.set(filename, bytes);
    return bytes;
  } catch {
    throw new NotFoundException('GIF not found');
  }
}
