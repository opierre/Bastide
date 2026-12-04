"""Inference endpoints, mounted under the settings prefix so the frontend has one surface."""

from typing import Annotated

from fastapi import APIRouter, Depends

from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.inference.client import InferenceClient, client_from_settings
from app.features.inference.ollama import ollama_client
from app.features.inference.schemas import InferenceHealth, OllamaDetection
from app.features.inference.service import InferenceService, detect_ollama
from app.features.settings.deps import get_settings_service
from app.features.settings.service import SettingsService

router = APIRouter(prefix="/api/v1/settings/inference", tags=["inference"])


def get_inference_client(
    settings: Annotated[SettingsService, Depends(get_settings_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> InferenceClient:
    """Build the client for the runtime this user has configured.

    Overridden in tests so no request leaves the process.
    """
    return client_from_settings(settings.get_or_create(user.id))


def get_ollama_client() -> InferenceClient:
    """The client pointed at Ollama's default address. Overridden in tests."""
    return ollama_client()


def _service(client: Annotated[InferenceClient, Depends(get_inference_client)]) -> InferenceService:
    return InferenceService(client)


@router.get("/health", response_model=InferenceHealth)
async def read_inference_health(
    service: Annotated[InferenceService, Depends(_service)],
) -> InferenceHealth:
    """Report whether the configured runtime answers, and which models it offers."""
    return await service.health()


@router.get("/ollama", response_model=OllamaDetection, dependencies=[Depends(get_current_user)])
async def read_ollama_detection(
    client: Annotated[InferenceClient, Depends(get_ollama_client)],
) -> OllamaDetection:
    """Report whether Ollama answers on its default loopback address, and its models."""
    return await detect_ollama(client)
