from pydantic import BaseModel, EmailStr, Field


class LoginRequest(BaseModel):
    email: EmailStr
    password: str
    store_slug: str


class LoginResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    store_id: str
    user_id: str
    role: str


class RefreshRequest(BaseModel):
    refresh_token: str


class RegisterStoreRequest(BaseModel):
    store_name: str = Field(..., min_length=1, max_length=255)
    store_slug: str = Field(..., pattern=r"^[a-z0-9](?:[a-z0-9-]{1,98}[a-z0-9])$")
    owner_email: EmailStr
    owner_password: str = Field(..., min_length=8)
    owner_full_name: str = Field(..., min_length=1, max_length=255)
    currency_code: str = "USD"
    timezone: str = "UTC"


class TokenData(BaseModel):
    user_id: str
    store_id: str
    role: str
    email: str
