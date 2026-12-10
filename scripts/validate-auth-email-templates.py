"""Static safety and completeness checks for the 13 Supabase Auth email drafts."""

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DIR = ROOT / "supabase/email-templates"
BRAND_MARKER = "__USKOCI_EMAIL_HEADER_URL__"
LINK_TEMPLATES = {"confirmation", "invite", "magic_link", "email_change", "recovery"}
SECURITY_TEMPLATES = {
    "password_changed_notification", "email_changed_notification",
    "phone_changed_notification", "identity_linked_notification",
    "identity_unlinked_notification", "mfa_factor_enrolled_notification",
    "mfa_factor_unenrolled_notification",
}
ALLOWED_VARIABLES = {
    "confirmation": {"ConfirmationURL"},
    "invite": {"ConfirmationURL"},
    "magic_link": {"ConfirmationURL"},
    "email_change": {"ConfirmationURL", "NewEmail"},
    "recovery": {"ConfirmationURL"},
    "reauthentication": {"Token"},
    "email_changed_notification": {"OldEmail", "Email"},
    "phone_changed_notification": {"OldPhone", "Phone"},
    "identity_linked_notification": {"Provider"},
    "identity_unlinked_notification": {"Provider"},
    "mfa_factor_enrolled_notification": {"FactorType"},
    "mfa_factor_unenrolled_notification": {"FactorType"},
}


def main() -> None:
    manifest = json.loads((DIR / "manifest.json").read_text(encoding="utf-8"))
    subjects = {key for key in manifest if key.startswith("mailer_subjects_")}
    templates = {key for key in manifest if key.startswith("mailer_templates_") and key.endswith("_content")}
    assert len(subjects) == len(templates) == 13
    expected = LINK_TEMPLATES | SECURITY_TEMPLATES | {"reauthentication"}
    assert {key.removeprefix("mailer_subjects_") for key in subjects} == expected
    assert {key.removeprefix("mailer_templates_").removesuffix("_content") for key in templates} == expected
    assert (ROOT / "assets/brand/email/uskoci-auth-header.png").is_file()

    for name in sorted(expected):
        subject = manifest[f"mailer_subjects_{name}"]
        filename = manifest[f"mailer_templates_{name}_content"]
        assert filename == f"{name}.html" and subject.startswith("USKOČI | ")
        html = (DIR / filename).read_text(encoding="utf-8")
        variables = set(re.findall(r"{{\s*\.([A-Za-z]+)\s*}}", html))
        assert variables <= ALLOWED_VARIABLES.get(name, set()), (name, variables)
        if name in LINK_TEMPLATES:
            assert "ConfirmationURL" in variables and html.count('href="{{ .ConfirmationURL }}"') >= 1
            assert not re.search(r">\s*{{\s*\.ConfirmationURL\s*}}\s*<", html), name
        if name == "reauthentication":
            assert variables == {"Token"}
        assert html.count(BRAND_MARKER) == 1
        assert 'lang="sr-Latn"' in html and "Vaš partner za svaki zadatak." in html
        assert "podrska@uskoci.rs" in html and 'href="https://uskoci.rs"' in html
        assert not re.search(r"<\s*(script|iframe|form|style)\b|<\s*img\b(?![^>]*" + re.escape(BRAND_MARKER) + r")", html, re.I)
        assert "__USKOCI_" not in html.replace(BRAND_MARKER, "") and "http://" not in html
    print("13 Auth templates: static checks PASS; verify DEV and email delivery separately")


if __name__ == "__main__":
    main()
