import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const rows = [];
const counts = {};
const fields = ['descriptionZh', 'stepsZh', 'commonMistakesZh', 'adjustmentsZh', 'safetyTipsZh'];
for (const file of ['FitRock/Resources/Data/exercises.json', 'FitRock/Resources/Data/equipments.json']) {
  const items = JSON.parse(fs.readFileSync(path.join(root, file), 'utf8'));
  counts[file] = items.length;
  for (const item of items) {
    for (const field of fields) {
      const values = item[field] == null ? [] : Array.isArray(item[field]) ? item[field] : [item[field]];
      values.forEach((text, index) => rows.push({ file, id: item.id, field, index, text }));
    }
  }
}

// This scanner covers the current static Swift literals, not arbitrary Swift expressions.
const file = 'FitRock/Features/ExerciseLibrary/ExerciseTeachingData.swift';
const source = fs.readFileSync(path.join(root, file), 'utf8');
const starts = [...source.matchAll(/"([^"\n]+)": ExerciseTeachingContent\(/g)];
counts[file] = starts.length;
for (let i = 0; i < starts.length; i++) {
  const block = source.slice(starts[i].index + starts[i][0].length, starts[i + 1]?.index ?? source.length);
  for (const match of block.matchAll(/"([^"\n]+)"/g)) {
    rows.push({ file, id: starts[i][1], text: match[1] });
  }
}

const guidanceFile = 'FitRock/Features/Guidance/GuidanceContent.swift';
const guidance = fs.readFileSync(path.join(root, guidanceFile), 'utf8');
const literals = [...guidance.matchAll(/"([^"\n]+)"/g)].map(match => match[1]);
counts[guidanceFile] = literals.length;
for (const text of literals) rows.push({ file: guidanceFile, text });

const normalize = text => text.normalize('NFKC').replace(/[\p{P}\p{Z}\s]/gu, '').toLowerCase();
const grouped = new Map();
for (const row of rows) {
  const key = normalize(row.text);
  if (key.length < 12) continue;
  const matches = grouped.get(key) ?? [];
  matches.push(row);
  grouped.set(key, matches);
}
const exact = [...grouped.values()].filter(matches => matches.length > 1);
const unique = [...grouped.entries()];
const grams = text => new Set(Array.from({ length: text.length - 2 }, (_, i) => text.slice(i, i + 3)));
const near = [];
for (let i = 0; i < unique.length; i++) {
  const [a, aRows] = unique[i];
  if (a.length < 16) continue;
  const aGrams = grams(a);
  for (let j = i + 1; j < unique.length; j++) {
    const [b, bRows] = unique[j];
    if (b.length < 16 || Math.min(a.length, b.length) / Math.max(a.length, b.length) < 0.7) continue;
    const bGrams = grams(b);
    const intersection = [...aGrams].filter(gram => bGrams.has(gram)).length;
    const similarity = intersection / (aGrams.size + bGrams.size - intersection);
    if (similarity >= 0.75) near.push({ similarity, a: aRows[0], b: bRows[0] });
  }
}

console.log(JSON.stringify({
  scope: 'Local teaching strings only; not a plagiarism or App Store binary scan.',
  method: 'NFKC, punctuation/space removal; exact >=12 characters; unique near pairs >=16 characters, length ratio >=0.7, character trigram Jaccard >=0.75. Thresholds are local triage heuristics, not Apple criteria.',
  counts,
  teachingStrings: rows.length,
  normalizedExactGroups: exact.length,
  exactOccurrences: exact.reduce((sum, group) => sum + group.length, 0),
  nearPairs: near.length,
  newGuidanceExactGroups: exact.filter(group => group.some(row => row.file === guidanceFile)).length,
  newGuidanceNearPairs: near.filter(pair => pair.a.file === guidanceFile || pair.b.file === guidanceFile).length,
  exact,
  near
}, null, 2));
