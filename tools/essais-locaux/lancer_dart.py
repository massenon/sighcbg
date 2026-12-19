"""Copie un test de tools/essais-locaux/dart/ dans packages/sync_dart/test/, le lance (ESSAI_DIR=<sortie>), le retire. Usage : python lancer_dart.py <nom_test_sans_extension> <dossier-sortie>"""
import os, pathlib, shutil, subprocess, sys
R = pathlib.Path(__file__).resolve().parents[2]
nom, sortie = sys.argv[1], pathlib.Path(sys.argv[2]).resolve()
sortie.mkdir(parents=True, exist_ok=True)
dst = R / "packages/sync_dart/test" / f"zz_{nom}_test.dart"
shutil.copy(R / "tools/essais-locaux/dart" / f"{nom}_test.dart", dst)
try:
    r = subprocess.run(["dart", "test", "test/" + dst.name, "-r", "expanded"], cwd=R / "packages/sync_dart", env=dict(os.environ, ESSAI_DIR=str(sortie)), shell=(os.name == "nt"), capture_output=True, text=True, encoding="utf-8", errors="replace")
    (sortie / "dart.log").write_text(r.stdout + r.stderr, encoding="utf-8")
    print(r.stdout[-3000:], r.stderr[-1500:]); sys.exit(r.returncode)
finally:
    dst.unlink(missing_ok=True)
