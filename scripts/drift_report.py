#!/usr/bin/env python3
"""Compare what Git renders (helm template) with what runs in the cluster.
Report has resource names, counts and field names only. No values."""
import datetime, json, pathlib, subprocess, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ENVS = ["dev", "staging", "prod"]
KINDS = ["Deployment", "ConfigMap", "Service"]

def sh(cmd, stdin=None):
    return subprocess.run(cmd, input=stdin, capture_output=True, text=True, check=True).stdout

def guard():
    ctx = sh(["kubectl", "config", "current-context"]).strip()
    if ctx != "kind-dg-cluster":
        sys.exit(f"REFUSED: kube context is '{ctx}', expected 'kind-dg-cluster'")

def fields(o):
    k = o["kind"]
    if k == "Deployment":
        c = o["spec"]["template"]["spec"]["containers"][0]
        return {"spec.replicas": o["spec"].get("replicas"),
                "image": c.get("image"),
                "resources.limits": c.get("resources", {}).get("limits"),
                "resources.requests": c.get("resources", {}).get("requests")}
    if k == "ConfigMap":
        return {"data": o.get("data", {})}
    if k == "Service":
        return {"nodePort": o["spec"]["ports"][0].get("nodePort")}
    return {}

def desired(env):
    rendered = sh(["helm", "template", "dg", str(ROOT / "chart"), "-f", str(ROOT / "envs" / f"{env}.yaml")])
    out = sh(["kubectl", "create", "-n", env, "-f", "-", "--dry-run=client", "-o", "json"], stdin=rendered)
    dec, items, i = json.JSONDecoder(), [], 0
    while True:
        while i < len(out) and out[i].isspace():
            i += 1
        if i >= len(out):
            break
        obj, i = dec.raw_decode(out, i)
        items.extend(obj["items"] if obj.get("kind") == "List" else [obj])
    return {(i["kind"], i["metadata"]["name"]): fields(i) for i in items if i["kind"] in KINDS}

def live(env):
    res = {}
    for kind in KINDS:
        items = json.loads(sh(["kubectl", "-n", env, "get", kind.lower(), "-o", "json"]))["items"]
        for i in items:
            if kind == "ConfigMap" and i["metadata"]["name"] == "kube-root-ca.crt":
                continue
            res[(kind, i["metadata"]["name"])] = fields(i)
    return res

def argo(env):
    a = json.loads(sh(["kubectl", "-n", "argocd", "get", "app", f"dg-{env}", "-o", "json"]))
    return {"sync": a["status"]["sync"]["status"], "health": a["status"]["health"]["status"],
            "auto_sync": "automated" in a["spec"].get("syncPolicy", {})}

def main():
    guard()
    report = {"generated_utc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%SZ"),
              "environments": {}}
    for env in ENVS:
        d, l = desired(env), live(env)
        drifted = []
        for key, want in d.items():
            if key not in l:
                drifted.append({"resource": f"{key[0]}/{key[1]}", "issue": "missing in cluster", "fields": []})
                continue
            diff = [f for f, v in want.items() if l[key].get(f) != v]
            if diff:
                drifted.append({"resource": f"{key[0]}/{key[1]}", "issue": "field mismatch", "fields": diff})
        unmanaged = [f"{k[0]}/{k[1]}" for k in l if k not in d]
        report["environments"][env] = {
            "argocd": argo(env), "managed_resources": len(d),
            "drifted_count": len(drifted), "drifted": drifted,
            "unmanaged_count": len(unmanaged), "unmanaged": unmanaged}
    (ROOT / "reports" / "drift-report.json").write_text(json.dumps(report, indent=2) + "\n")
    md = [f"# Drift report\n", f"Generated: {report['generated_utc']}\n",
          "Names, counts and field names only. No values.\n",
          "| Env | Argo sync | Health | Auto-sync | Managed | Drifted | Unmanaged |",
          "|-----|-----------|--------|-----------|---------|---------|-----------|"]
    for env, e in report["environments"].items():
        a = e["argocd"]
        md.append(f"| {env} | {a['sync']} | {a['health']} | {a['auto_sync']} | {e['managed_resources']} | {e['drifted_count']} | {e['unmanaged_count']} |")
    for env, e in report["environments"].items():
        for d in e["drifted"]:
            md.append(f"\n- **{env}** `{d['resource']}`: {d['issue']} ({', '.join(d['fields']) or 'n/a'})")
        for u in e["unmanaged"]:
            md.append(f"\n- **{env}** unmanaged: `{u}`")
    (ROOT / "reports" / "drift-report.md").write_text("\n".join(md) + "\n")
    print("\n".join(md))
    total = sum(e["drifted_count"] + e["unmanaged_count"] for e in report["environments"].values())
    sys.exit(1 if total else 0)

if __name__ == "__main__":
    main()
