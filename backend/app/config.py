from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")

    asr_provider: str = Field(default="mock", description="mock|sunbird")
    tts_provider: str = Field(default="mock", description="mock|mansa")
    sunbird_api_url: str = Field(default="", description="Optional ASR API endpoint")
    sunbird_api_key: str = Field(default="", description="Optional ASR API key")
    mansa_api_url: str = Field(default="", description="Optional TTS API endpoint")
    mansa_api_key: str = Field(default="", description="Optional TTS API key")

    # CAIMEX OpenAI-compatible gateway (E-Novate required language layer)
    caimex_api_key: str = Field(default="", description="CAIMEX API key (sk-or-...)")
    caimex_api_base_url: str = Field(
        default="https://api.caimex.ai/v1",
        description="OpenAI-compatible CAIMEX base URL",
    )
    caimex_model: str = Field(default="caimex/auto", description="CAIMEX model id")
    demo_mode: bool = Field(
        default=False,
        description="Force local demo fallbacks even when CAIMEX is configured",
    )


settings = Settings()
