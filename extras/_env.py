"""Carga la configuración de MineOpsDocker: variables de entorno > fichero MINEOPS_ENV > .env del repo."""
import os
def load():
    f = os.environ.get("MINEOPS_ENV") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".env")
    env = {}
    if os.path.exists(f):
        for line in open(f):
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line: continue
            k, v = line.split("=", 1); v = v.split(" #")[0].strip().strip('"').strip("'")
            env[k.strip()] = v
    env.update({k: v for k, v in os.environ.items()})
    return env
