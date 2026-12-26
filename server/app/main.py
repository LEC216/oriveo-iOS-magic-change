from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

app = FastAPI(
    title="LecStudio Control Plane",
    version="0.1.0",
    description="VPS-hosted control plane for LecStudio iOS clients and autonomous agents.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=[],
    allow_credentials=True,
    allow_methods=["GET", "POST", "PATCH", "DELETE"],
    allow_headers=["Authorization", "Content-Type", "X-Request-ID"],
)


@app.get("/health/live", tags=["health"])
async def liveness() -> dict[str, str]:
    return {"status": "ok", "service": "lecstudio"}


@app.get("/health/ready", tags=["health"])
async def readiness() -> dict[str, str]:
    # Readiness will include database, queue and model-provider checks as they are added.
    return {"status": "ready", "service": "lecstudio"}
