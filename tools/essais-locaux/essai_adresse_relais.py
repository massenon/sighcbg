"""ESSAI LOCAL 4 : adresse du relais proposée à l'activation de la mère (graine de TEST + cas /RELAIS). Aucun fichier dans ~/.sigh-cbg ni dans le clone (graine et sorties en dossier temporaire).
Usage : python essai_adresse_relais.py [adresse]   (défaut https://relais-essai.exemple.bj : adresse d’exemple, aucun appel réseau n'est fait)"""
import json, os, pathlib, shutil, subprocess, sys, tempfile
R = pathlib.Path(__file__).resolve().parents[2]
adresse = sys.argv[1] if len(sys.argv) > 1 else "https://relais-essai.exemple.bj"
graine = pathlib.Path(tempfile.mkdtemp(prefix="graine-essai-"))
(graine / "donnees-editeur.json").write_text(json.dumps({"relais": adresse}), encoding="utf-8")
dst = R / "apps/poste/test/zz_essai_local_adresse_relais_test.dart"
shutil.copy(R / "tools/essais-locaux/dart/essai_local_adresse_relais_test.dart", dst)
try:
    r = subprocess.run(["flutter", "test", "test/" + dst.name, "--no-pub"], cwd=R / "apps/poste", env=dict(os.environ, ESSAI_GRAINE_DIR=str(graine)), shell=(os.name == "nt"), capture_output=True, text=True, encoding="utf-8", errors="replace")
    print(r.stdout[-3500:], r.stderr[-1500:]); sys.exit(r.returncode)
finally:
    dst.unlink(missing_ok=True); shutil.rmtree(graine, ignore_errors=True)
