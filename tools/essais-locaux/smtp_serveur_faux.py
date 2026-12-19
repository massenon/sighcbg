"""Serveur SMTP de TEST (asyncio, sans dépendance) : accepte tout, ne relaie rien, écrit chaque message brut dans <dossier>/msg-N.eml. Usage : python smtp_serveur_faux.py <port> <dossier>"""
import asyncio, sys, pathlib
port, dossier = int(sys.argv[1]), pathlib.Path(sys.argv[2]); dossier.mkdir(parents=True, exist_ok=True)
n = 0
async def client(r, w):
    global n
    w.write(b"220 faux-smtp.local ESMTP essai\r\n"); await w.drain()
    data = False; buf = []
    while True:
        l = await r.readline()
        if not l: break
        if data:
            if l == b".\r\n":
                n += 1; (dossier / f"msg-{n}.eml").write_bytes(b"".join(buf)); buf = []; data = False
                w.write(b"250 2.0.0 OK\r\n")
            else: buf.append(l[1:] if l.startswith(b"..") else l); continue
        else:
            c = l.strip().upper()
            if c.startswith(b"EHLO"): w.write(b"250-faux-smtp.local\r\n250 8BITMIME\r\n")
            elif c.startswith(b"HELO"): w.write(b"250 faux-smtp.local\r\n")
            elif c.startswith(b"DATA"): data = True; w.write(b"354 go\r\n")
            elif c.startswith(b"QUIT"): w.write(b"221 bye\r\n"); await w.drain(); break
            else: w.write(b"250 OK\r\n")
        await w.drain()
    w.close()
async def main():
    s = await asyncio.start_server(client, "127.0.0.1", port)
    print("PRET", flush=True)
    async with s: await s.serve_forever()
asyncio.run(main())
