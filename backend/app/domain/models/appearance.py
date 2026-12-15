"""Saved adult appearance, independent of gender and legacy sprite IDs."""
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class CharacterAppearance(BaseModel):
    model_config = ConfigDict(extra="forbid")

    version: Literal[1] = 1
    base: Literal["male", "female"]
    skin: Literal["fair", "light", "medium", "tan", "brown", "deep"] = "medium"
    face: Literal["oval", "round", "angular"] = "oval"
    eyes: Literal["brown", "hazel", "green", "blue", "grey"] = "brown"
    hair: Literal["short", "cropped", "tied", "long", "bald"] = "short"
    hair_color: str = Field(default="#493629", pattern=r"^#[0-9a-fA-F]{6}$")
    clothing: Literal["tunic", "workwear", "dress"] = "tunic"
    clothing_color: str = Field(default="#526d61", pattern=r"^#[0-9a-fA-F]{6}$")
    footwear: Literal["boots", "shoes", "sandals"] = "boots"
    facial_hair: Literal["none", "stubble", "beard"] = "none"


def adult_base(entity):
    look = getattr(entity, "appearance", None)
    if look:
        return "adult_" + look.base
    key = entity.avatar_id.value
    if key in ("adult_male", "adult_female"):
        return key
    female = entity.gender == "female" or (entity.gender != "male" and key in {"juniper","scout","herbalist","cook","artisan"})
    return "adult_female" if female else "adult_male"
