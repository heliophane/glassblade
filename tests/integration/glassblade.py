"""Run inside the isolated Synapse container after register-pair."""
import json
import ssl
import sqlite3
import sys
import urllib.request
import urllib.parse
import io
from PIL import Image
from pathlib import Path


def seed():
    fixture = json.loads(Path("/data/fixture.json").read_text())
    context = ssl.create_default_context(cafile="/data/ca.crt")
    headers = {"Content-Type": "application/json"}

    def post(method, content, verb="POST"):
        request = urllib.request.Request(
            "https://127.0.0.1:8448/_matrix/client/v3/" + method,
            data=json.dumps(content).encode(), headers=headers, method=verb,
        )
        with urllib.request.urlopen(request, context=context, timeout=15) as result:
            return json.load(result)

    auth = post("login", {
        "type": "m.login.password",
        "identifier": {"type": "m.id.user", "user": fixture["scenario_alice_username"]},
        "password": fixture["scenario_alice_password"],
    })
    headers["Authorization"] = "Bearer " + auth["access_token"]
    try:
        for name in ("First", "Second"):
            post("createRoom", {
                "name": name, "preset": "private_chat",
                "initial_state": [{
                    "type": "m.room.encryption", "state_key": "",
                    "content": {"algorithm": "m.megolm.v1.aes-sha2"},
                }],
            })
        incoming = post("createRoom", {
            "name": "Incoming", "preset": "private_chat",
            "invite": ["@" + fixture["scenario_bob_username"] + ":twayblade.test"],
        })["room_id"]
    finally:
        post("logout", {})

    del headers["Authorization"]
    other = post("login", {
        "type": "m.login.password",
        "identifier": {"type": "m.id.user", "user": fixture["scenario_bob_username"]},
        "password": fixture["scenario_bob_password"],
    })
    headers["Authorization"] = "Bearer " + other["access_token"]
    try:
        room = "rooms/" + urllib.parse.quote(incoming, safe="")
        post(room + "/join", {})
        png = io.BytesIO()
        Image.new("RGB", (320, 240), color="navy").save(png, "PNG")
        request = urllib.request.Request(
            "https://127.0.0.1:8448/_matrix/media/v3/upload",
            data=png.getvalue(), headers={**headers, "Content-Type": "image/png"},
        )
        with urllib.request.urlopen(request, context=context, timeout=15) as response:
            uri = json.load(response)["content_uri"]
        post(room + "/send/m.room.message/incoming", {
            "msgtype": "m.image", "body": "incoming.png", "url": uri,
            "info": {"mimetype": "image/png", "w": 320, "h": 240, "size": len(png.getvalue())},
        }, "PUT")
    finally:
        post("logout", {})


def verify():
    # The scenario account is newly generated for this run. Read counts only.
    fixture = json.loads(Path("/data/fixture.json").read_text())
    sender = "@" + fixture["scenario_alice_username"] + ":twayblade.test"
    with sqlite3.connect("file:/data/homeserver.db?mode=ro", uri=True) as database:
        counts = dict(database.execute(
            "SELECT type, count(*) FROM events WHERE sender = ? "
            "AND type IN ('m.room.encrypted', 'm.room.message') GROUP BY type",
            (sender,),
        ))
        uploads = database.execute(
            "SELECT media_id, media_type FROM local_media_repository WHERE user_id = ?",
            (sender,),
        ).fetchall()
    if counts != {"m.room.encrypted": 3}:
        raise SystemExit("Unexpected encrypted or plaintext message count.")
    if len(uploads) != 3:
        raise SystemExit("Expected an image, its thumbnail and a document.")
    for media_id, content_type in uploads:
        path = Path("/data/media/local_content") / media_id[:2] / media_id[2:4] / media_id[4:]
        with path.open("rb") as media:
            header = media.read(8)
        if len(header) != 8 or header.startswith((b"\x89PNG", b"GB-FILE!")) or content_type != "application/octet-stream":
            raise SystemExit("Unexpected media format in encrypted room.")
    print("Synapse verified three encrypted events, zero plaintext messages and three opaque uploads from the Swift client.")


try:
    {"seed": seed, "verify": verify}[sys.argv[1]]()
except Exception:
    raise SystemExit("Isolated Glassblade fixture failed.") from None
