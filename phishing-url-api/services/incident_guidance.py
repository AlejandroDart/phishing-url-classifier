"""Defensive first steps for incidents the user says have already happened."""

import re
import unicodedata


_REPORT = re.compile(
    r"\b(?P<negation>(?:no|nunca|ni)\s+)?"
    r"(?P<action>comparti|envie|entregue|ingrese|meti|puse|introduje|di|"
    r"escribi|aprobe|autorice|hice clic|hice|abri|pinche|pulse|toque|entre)"
    r"\s+(?:(?:en|a|mi|mis|el|la|los|las|un|una|ese|esa|este|esta)\s+)*"
    r"(?P<object>datos bancarios|datos de (?:mi |la )?tarjeta|"
    r"numero de (?:mi |la )?tarjeta|tarjeta|transferencia|pago|"
    r"contrasena\b|clave\b|credenciales\b|codigo(?: de verificacion)?\b|"
    r"enlace\b|link\b|pagina\b|sitio\b|https?://)"
)

_FINANCIAL = {
    "tarjeta", "transferencia", "pago", "datos bancarios",
    "datos de mi tarjeta", "datos de la tarjeta", "datos de tarjeta",
    "numero de mi tarjeta", "numero de la tarjeta", "numero de tarjeta",
}
_CREDENTIALS = {"contrasena", "clave", "credenciales"}
_VERIFICATION_CODES = {"codigo", "codigo de verificacion"}
_SHARED = {
    "comparti", "envie", "entregue", "ingrese", "meti", "puse",
    "introduje", "di", "escribi",
}


def incident_guidance(question: str) -> str | None:
    normalized = "".join(
        char for char in unicodedata.normalize("NFKD", question.casefold())
        if not unicodedata.combining(char)
    )
    reports = [
        (match["action"], match["object"])
        for match in _REPORT.finditer(normalized)
        if not match["negation"]
    ]

    if any(
        obj in _FINANCIAL and action in _SHARED | {"aprobe", "autorice", "hice"}
        for action, obj in reports
    ):
        return (
            "Contacta ahora a tu banco desde su app o número oficial. "
            "Reporta lo ocurrido, solicita bloquear el medio de pago afectado "
            "y revisa si hay movimientos que no reconoces."
        )
    if any(obj in _CREDENTIALS and action in _SHARED for action, obj in reports):
        return (
            "Cambia inmediatamente la contraseña desde el sitio o la app oficial, "
            "cierra las sesiones activas y habilita autenticación multifactor. "
            "Si usabas la misma contraseña en otros servicios, cámbiala también allí."
        )
    if any(
        obj in _VERIFICATION_CODES and action in _SHARED for action, obj in reports
    ):
        return (
            "Abre la app o el sitio oficial del servicio, revisa los accesos "
            "recientes y cierra las sesiones desconocidas. Si el código era "
            "bancario o autorizaba un pago, contacta al banco de inmediato. "
            "No vuelvas a compartir el código."
        )
    if any(
        action in {"abri", "pinche", "pulse", "toque", "entre", "hice clic"}
        and obj in {"enlace", "link", "pagina", "sitio", "http://", "https://"}
        for action, obj in reports
    ):
        return (
            "Cierra la página y revisa si se descargó un archivo o si diste "
            "permisos al sitio. Si escribiste una contraseña, código o datos "
            "bancarios, dime solo qué tipo de dato fue para orientarte."
        )
    return None
