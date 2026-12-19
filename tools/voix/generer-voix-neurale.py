#!/usr/bin/env python3
"""Génère les clips d'annonce par synthèse neuronale (edge-tts) puis les convertit en WAV PCM 16 bits mono 22050 Hz.

Usage : python tools/voix/generer-voix-neurale.py [--voix fr-FR-DeniseNeural] [--sortie DOSSIER] [--phrases phrases.json]
Prérequis : pip install edge-tts ; ffmpeg dans le PATH.
Seules les phrases génériques de phrases.json sont envoyées au service (aucune donnée de patient).
Le service est en ligne : la génération se fait une fois, les clips sont livrés dans le dépôt.
"""
import argparse, asyncio, json, subprocess, tempfile
from pathlib import Path
import edge_tts

ici = Path(__file__).resolve().parent
p = argparse.ArgumentParser()
p.add_argument('--voix', default='fr-FR-DeniseNeural')
p.add_argument('--phrases', default=str(ici / 'phrases.json'))
p.add_argument('--sortie', default=str(ici.parent.parent / 'apps/poste/assets/audio/voix'))
a = p.parse_args()

cfg = json.loads(Path(a.phrases).read_text(encoding='utf-8'))
sortie = Path(a.sortie); sortie.mkdir(parents=True, exist_ok=True)

async def un(phrase, wav):
    with tempfile.TemporaryDirectory() as t:
        mp3 = Path(t) / 'c.mp3'
        await edge_tts.Communicate(phrase, a.voix).save(str(mp3))
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', str(mp3), '-ac', '1', '-ar', '22050',
                        '-c:a', 'pcm_s16le', str(wav)], check=True)

async def main():
    clips = {}
    for e in cfg['phrases']:
        await un(e['phrase'], sortie / f"{e['code']}.wav")
        clips[e['code']] = e['phrase']
    man = {
        '_doc': "Voix de synthèse NEURONALE de repli. Un enregistrement humain la remplace (même nom de fichier) ; la phrase ci-dessous est celle pour laquelle le clip a été généré : le poste ne lit le clip que si elle est celle de l'événement aujourd'hui.",
        'voix': f'Microsoft Edge neural TTS ({a.voix})',
        'source': 'edge-tts (service de synthèse vocale en ligne de Microsoft Edge), pip install edge-tts',
        'licence': "Voix générée par synthèse neuronale, PAS un enregistrement humain. Les conditions d'usage du service n'ont pas été vérifiées : à vérifier auprès de l'éditeur avant tout usage commercial.",
        'genere': '2026-12-03',
        'identite': cfg['clinique'],
        'format': cfg['format'],
        'clips': clips,
    }
    (sortie / 'manifeste.json').write_text(json.dumps(man, ensure_ascii=False, indent=2), encoding='utf-8')

asyncio.run(main())
