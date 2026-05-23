"""Router Worker – fans out HTTP requests to the inference worker via RPC.

This is the TypeScript worker equivalent reimplemented in Python for
simplicity. It receives requests from the API gateway and dispatches
them to the inference worker over the internal subnet.
"""

import os
import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI(title="III Router Worker", version="0.1.0")

INFERENCE_WORKER_URL = os.getenv(
    "INFERENCE_WORKER_URL", "http://10.0.1.3:8001"
)


class RPCRequest(BaseModel):
    request_id: str
    prompt: str
    max_tokens: int = 128
    temperature: float = 0.7


@app.post("/rpc/infer")
async def route_inference(req: RPCRequest):
    """Route the inference request to the inference worker."""
    try:
        async with httpx.AsyncClient(timeout=60.0) as client:
            r = await client.post(
                f"{INFERENCE_WORKER_URL}/rpc/infer",
                json=req.model_dump(),
            )
            r.raise_for_status()
            return r.json()
    except httpx.ConnectError:
        raise HTTPException(status_code=503, detail="Inference worker unreachable")
    except httpx.HTTPStatusError as e:
        raise HTTPException(status_code=502, detail=f"Inference error: {e.response.text}")


@app.get("/health")
def health():
    return {"status": "healthy", "role": "router"}
