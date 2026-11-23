import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { SOURCES, manques } from './telecharger-tesseract.mjs';

test('les empreintes épinglées sont des SHA-256 et les sources viennent des dépôts officiels', () => {
  for (const s of SOURCES) {
    assert.match(s.sha256, /^[0-9a-f]{64}$/);
    assert.match(s.url, /^https:\/\/(github\.com\/(UB-Mannheim|tesseract-ocr)\/|raw\.githubusercontent\.com\/tesseract-ocr\/)/);
  }
  assert.deepEqual(SOURCES.map((s) => s.nom).sort(), ['eng.traineddata', 'fra.traineddata', 'tesseract-ocr-w64-setup-5.4.0.20240606.exe']);
});

test('un dossier vide ou aux données altérées est dit incomplet', () => {
  const d = mkdtempSync(join(tmpdir(), 'ocr-'));
  assert.deepEqual(manques(d), ['tesseract.exe', 'tessdata/fra.traineddata', 'tessdata/eng.traineddata']);
  mkdirSync(join(d, 'tessdata'));
  writeFileSync(join(d, 'tesseract.exe'), 'x');
  writeFileSync(join(d, 'tessdata', 'fra.traineddata'), 'altéré');
  assert.deepEqual(manques(d), ['tessdata/fra.traineddata', 'tessdata/eng.traineddata']);
});
