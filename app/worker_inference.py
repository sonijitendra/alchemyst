"""Inference Worker – hosts the SLM and exposes an RPC endpoint.

In a real deployment this would load the actual model via
transformers / llama.cpp. For the assignment we simulate inference
to demonstrate the distributed architecture.
"""

import os
import time
import random
from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="III Inference Worker", version="0.1.0")

MODEL_NAME = os.getenv("MODEL_NAME", "tinyllama-1.1b-chat")


class InferenceRPCRequest(BaseModel):
    request_id: str
    prompt: str
    max_tokens: int = 128
    temperature: float = 0.7


class InferenceRPCResponse(BaseModel):
    request_id: str
    completion: str
    model: str
    tokens_used: int


@app.post("/rpc/infer", response_model=InferenceRPCResponse)
def infer(req: InferenceRPCRequest):
    """Run inference on the loaded model.

    NOTE: This is a simulation. In production, you would call
    the actual model here (e.g., via transformers pipeline,
    llama-cpp-python, or vLLM).
    """
    # Simulate model latency (50-300ms)
    latency = random.uniform(0.05, 0.3)
    time.sleep(latency)

    # Simulate a completion
    tokens = min(req.max_tokens, random.randint(20, 80))
    completion = (
        f"[Simulated response from {MODEL_NAME}] "
        f"Based on your prompt '{req.prompt[:50]}...', "
        f"here is a generated response with {tokens} tokens. "
        f"In production, this would be actual model output."
    )

    return InferenceRPCResponse(
        request_id=req.request_id,
        completion=completion,
        model=MODEL_NAME,
        tokens_used=tokens,
    )


@app.get("/health")
def health():
    return {"status": "healthy", "model": MODEL_NAME}
