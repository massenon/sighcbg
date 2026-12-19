"""ESSAI LOCAL 1 : réponse d'enquête de satisfaction déposée depuis un VRAI navigateur (Chromium, mobile émulé).
Lance le test Dart (relais PHP jetable + mère de test), pilote la page publique avec Playwright, vérifie l'enveloppe opaque au relais
(base SQLite jetable), puis laisse la mère relever et déchiffrer. Aucun accès réseau externe. Usage : python satisfaction_navigateur.py [dossier-sortie]
"""
import json, os, shutil, sqlite3, subprocess, sys, time, pathlib
from playwright.sync_api import sync_playwright

RACINE = pathlib.Path(__file__).resolve().parents[2]
sortie = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else RACINE / "tools/essais-locaux/sortie/satisfaction").resolve()
shutil.rmtree(sortie, ignore_errors=True); sortie.mkdir(parents=True, exist_ok=True)
src = RACINE / "tools/essais-locaux/dart/essai_local_navigateur_reel_test.dart"
dst = RACINE / "packages/sync_dart/test/zz_essai_local_navigateur_reel_test.dart"
shutil.copy(src, dst)
env = dict(os.environ, ESSAI_DIR=str(sortie))
log = open(sortie / "dart.log", "w", encoding="utf-8")
proc = subprocess.Popen(["dart", "test", "test/zz_essai_local_navigateur_reel_test.dart", "-r", "expanded"], cwd=RACINE / "packages/sync_dart", env=env, stdout=log, stderr=subprocess.STDOUT, shell=(os.name == "nt"))
rapport = {}
try:
    info = sortie / "info.json"
    for _ in range(600):
        if info.exists() and info.read_text().strip(): break
        if proc.poll() is not None: raise SystemExit("le test Dart s'est arrêté : voir " + str(sortie / "dart.log"))
        time.sleep(0.5)
    time.sleep(0.3)
    info = json.loads(info.read_text())
    url = f"{info['relais']}/satisfaction/{info['jeton']}"
    texte_secret = "Commentaire-secret-ZEBRE-4217 : accueil très chaleureux"
    with sync_playwright() as p:
        b = None
        for canal in (os.environ.get("ESSAI_CANAL"), None, "chrome", "msedge"):
            try:
                b = p.chromium.launch(headless=True, **({"channel": canal} if canal else {})); rapport["navigateur"] = f"{canal or 'chromium Playwright'} {b.version}"; break
            except Exception as e:
                rapport.setdefault("navigateurs_ignores", []).append(str(e)[:80])
        if b is None: raise SystemExit("aucun navigateur : playwright install chromium")
        ctx = b.new_context(**p.devices["Pixel 7"])
        pg = ctx.new_page()
        erreurs = []
        pg.on("console", lambda m: erreurs.append(m.text) if m.type == "error" else None)
        pg.on("pageerror", lambda e: erreurs.append(str(e)))
        requetes = []
        pg.on("request", lambda r: requetes.append(r.url))
        rep = pg.goto(url)
        try:
            pg.wait_for_selector("#sat-formulaire:not([hidden])", timeout=15000)
        except Exception:
            pg.screenshot(path=str(sortie / "00-echec-affichage.png"), full_page=True)
            rapport["echec_affichage"] = {"erreurs_console": erreurs, "etat": pg.inner_text("#sat-sans-js")}
            raise
        pg.wait_for_load_state("networkidle")
        pg.screenshot(path=str(sortie / "01-page-mobile.png"), full_page=True)
        # design : police, couleurs, logo, slogan
        r = pg.evaluate("""() => { const cs = (s, p) => getComputedStyle(document.querySelector(s))[p];
          return { statut: null, titre: document.title, police: cs('body','fontFamily'), policeChargee: document.fonts.check('16px Inter'),
            barre: cs('.entete','backgroundColor'), bouton: cs('.btn','backgroundColor'), clinique: document.querySelector('.clinique').textContent,
            devise: (document.querySelector('.devise')||{}).textContent, logo: document.querySelector('.entete img').naturalWidth,
            largeurDefilement: document.documentElement.scrollWidth, largeurFenetre: innerWidth,
            domaines: [...new Set(performance.getEntriesByType('resource').map(e => new URL(e.name).host))] }; }""")
        r["statut"] = rep.status
        r["enteteCsp"] = rep.headers.get("content-security-policy", "")[:80]
        rapport["page"] = r
        # remplissage
        champs = pg.evaluate("() => [...document.querySelectorAll('#sat-formulaire select, #sat-formulaire textarea')].map(e => [e.tagName, e.name])")
        rapport["champs"] = champs
        for tag, nom in champs:
            if tag == "SELECT":
                opts = pg.eval_on_selector(f'[name="{nom}"]', "e => [...e.options].map(o => o.value).filter(Boolean)")
                pg.select_option(f'[name="{nom}"]', "Oui" if "Oui" in opts else opts[-1] if "5" not in opts else "5")
            else:
                pg.fill(f'[name="{nom}"]', texte_secret)
        pg.screenshot(path=str(sortie / "02-formulaire-rempli.png"), full_page=True)
        with pg.expect_response(lambda r: r.url.endswith("/reponse")) as ri:
            pg.click("#sat-formulaire button[type=submit]")
        depot = ri.value
        corps_envoye = ri.value.request.post_data
        pg.wait_for_selector("#sat-merci:not([hidden])")
        pg.screenshot(path=str(sortie / "03-merci.png"), full_page=True)
        rapport["depot"] = {"statut": depot.status, "corps_depot_octets": len(corps_envoye or ""), "enveloppe_en_clair": texte_secret in (corps_envoye or "")}
        rapport["erreurs_console"] = erreurs
        rapport["hotes_requetes"] = sorted({r.split('/')[2] for r in requetes})
        b.close()
    # le relais : enveloppe opaque
    db = sqlite3.connect(info["base"]); db.row_factory = sqlite3.Row
    lignes = [dict(r) for r in db.execute("select * from satisfaction_enveloppes")]
    brut = json.dumps(lignes, default=str)
    rapport["relais"] = {"enveloppes": len(lignes), "colonnes": list(lignes[0].keys()) if lignes else [],
                         "texte_en_clair_trouve": texte_secret in brut or "ZEBRE" in brut or "chaleureux" in brut,
                         "extrait": {k: (str(v)[:60] + "...") for k, v in (lignes[0].items() if lignes else [])}}
    (sortie / "navigateur-fini").write_text("ok")
    proc.wait(timeout=240)
    rel = sortie / "releve.json"
    rapport["mere"] = {"reponses": json.loads(rel.read_text()) if rel.exists() else None, "texte_secret_retrouve": rel.exists() and "ZEBRE-4217" in rel.read_text(encoding="utf-8")}
    lignes = [dict(r) for r in db.execute("select * from satisfaction_enveloppes")]
    rapport["relais"]["enveloppes_apres_acquittement"] = len(lignes)
    rapport["dart_code_retour"] = proc.returncode
finally:
    if proc.poll() is None: subprocess.run(["taskkill", "/F", "/T", "/PID", str(proc.pid)], capture_output=True) if os.name == "nt" else proc.kill()
    log.close()
    try: dst.unlink()
    except FileNotFoundError: pass
(sortie / "rapport.json").write_text(json.dumps(rapport, indent=2, ensure_ascii=False), encoding="utf-8")
print(json.dumps(rapport, indent=2, ensure_ascii=False))
