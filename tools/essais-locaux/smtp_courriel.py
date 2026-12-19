"""ESSAI LOCAL 3 : envoi SMTP du relais vers un serveur SMTP local de test (aucun vrai envoi). Vérifie From, Reply-To, objet, corps, absence d'une autre clinique.
Usage : python smtp_courriel.py [dossier-sortie]"""
import base64, email, email.policy, json, os, pathlib, re, shutil, socket, subprocess, sys, tempfile, time
R = pathlib.Path(__file__).resolve().parents[2]; WEB = R / "apps/web"
sortie = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else R / "tools/essais-locaux/sortie/smtp").resolve()
shutil.rmtree(sortie, ignore_errors=True); sortie.mkdir(parents=True, exist_ok=True)
tmp = pathlib.Path(tempfile.mkdtemp(prefix="essai-smtp-")); (tmp / "vues").mkdir()
s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
rel = lambda n: os.path.relpath(tmp / n, WEB).replace("\\", "/")
env = dict(os.environ, APP_KEY="base64:" + base64.b64encode(bytes(range(1, 33))).decode(), APP_ENV="local", APP_DEBUG="false", DB_CONNECTION="sqlite", DB_DATABASE=str(tmp / "r.sqlite"),
           SESSION_DRIVER="array", CACHE_STORE="array", QUEUE_CONNECTION="sync", LOG_CHANNEL="stderr", MAIL_MAILER="log", VIEW_COMPILED_PATH=str(tmp / "vues"),
           APP_PACKAGES_CACHE=rel("p.php"), APP_SERVICES_CACHE=rel("s.php"), APP_CONFIG_CACHE=rel("c.php"), APP_ROUTES_CACHE=rel("ro.php"), APP_EVENTS_CACHE=rel("e.php"), ESSAI_SMTP_PORT=str(port))
(tmp / "r.sqlite").touch()
srv = subprocess.Popen([sys.executable, str(pathlib.Path(__file__).parent / "smtp_serveur_faux.py"), str(port), str(sortie / "recus")], stdout=subprocess.PIPE, text=True)
try:
    srv.stdout.readline()
    m = subprocess.run(["php", "artisan", "migrate", "--force", "--no-interaction"], cwd=WEB, env=env, capture_output=True, text=True)
    assert m.returncode == 0, m.stderr + m.stdout
    e = subprocess.run(["php", str(pathlib.Path(__file__).parent / "smtp_envoi.php")], env=env, capture_output=True, text=True, encoding="utf-8")
    print(e.stdout, e.stderr[-800:])
    time.sleep(0.5)
    rapport = []
    for f in sorted((sortie / "recus").glob("*.eml")):
        msg = email.message_from_bytes(f.read_bytes(), policy=email.policy.default)
        corps = msg.get_body(preferencelist=("plain", "html")).get_content()
        brut = f.read_text("utf-8", errors="replace") + corps
        rapport.append({"fichier": f.name, "From": str(msg["From"]), "To": str(msg["To"]), "Reply-To": str(msg["Reply-To"]), "Subject": str(msg["Subject"]), "type": msg.get_content_type(),
                        "corps": corps, "autre_clinique": bool(re.search(r"baguidi|CBG|As du C|Parakou|SIGH-CBG", brut, re.I))})
    (sortie / "rapport.json").write_text(json.dumps(rapport, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps(rapport, indent=2, ensure_ascii=False))
finally:
    srv.kill(); shutil.rmtree(tmp, ignore_errors=True)
