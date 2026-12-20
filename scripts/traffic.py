"""Trafic varié vers le backend et le frontend, lancé dans le cluster par `make traffic`.

Alimente le dashboard Grafana et les alertes : CRUD complet (chaque item créé
est supprimé), des 404 et des 500 volontaires sur /api/error. Les requêtes
vers le frontend produisent des logs nginx (phase 5).
"""
import json
import os
import time
import urllib.error
import urllib.request

BACKEND_URL = os.environ.get("BACKEND_URL", "http://backend:8000")
FRONTEND_URL = os.environ.get("FRONTEND_URL", "http://frontend")
DURATION_SECONDS = int(os.environ.get("DURATION", "600"))
PAUSE_SECONDS = 0.2


def call(method, url, body=None):
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method,
                                     headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, b""
    except OSError:
        return "unreachable", b""


def crud_cycle(iteration):
    statuses = [call("GET", f"{BACKEND_URL}/api/items")[0]]
    status, payload = call("POST", f"{BACKEND_URL}/api/items", {"title": f"trafic {iteration}"})
    statuses.append(status)
    if status != 201:
        return statuses
    item_id = json.loads(payload)["id"]
    statuses.append(call("PUT", f"{BACKEND_URL}/api/items/{item_id}",
                         {"title": f"trafic {iteration} modifié"})[0])
    statuses.append(call("DELETE", f"{BACKEND_URL}/api/items/{item_id}")[0])
    return statuses


def main():
    deadline = time.time() + DURATION_SECONDS
    counts = {}
    iteration = 0
    while time.time() < deadline:
        iteration += 1
        statuses = crud_cycle(iteration)
        statuses.append(call("GET", f"{BACKEND_URL}/api/items/0")[0])
        statuses.append(call("GET", f"{FRONTEND_URL}/")[0])
        if iteration % 5 == 0:
            statuses.append(call("GET", f"{BACKEND_URL}/api/error")[0])
        if iteration % 7 == 0:
            statuses.append(call("POST", f"{BACKEND_URL}/api/error")[0])
        for status in statuses:
            counts[status] = counts.get(status, 0) + 1
        if iteration % 50 == 0:
            print(f"{iteration} cycles, statuts : {counts}", flush=True)
        time.sleep(PAUSE_SECONDS)
    print(f"Terminé après {iteration} cycles, statuts : {counts}", flush=True)


if __name__ == "__main__":
    main()
