"""When two typed names are the same institution."""

import unicodedata


def institution_key(name: str) -> str:
    """The form a name is matched by: no accents, case, extra spaces or curly apostrophes.

    Names that differ otherwise stay apart; only the user can say they are one institution.
    """
    decomposed = unicodedata.normalize("NFD", name.replace("’", "'"))
    bare = "".join(char for char in decomposed if not unicodedata.combining(char))
    return " ".join(bare.casefold().split())
