#!/usr/bin/env bash
# =====================================================================
# Overi cosign podpis obrazu LiteLLM, na ktery ukazuje 03-quadlets.sh.
#
# PROC: digest v Image= je pin proti tichemu posunu tagu, ale sam o sobe
# nerika, ze obraz vydal BerriAI. Podpis ano: keyless cosign, certifikat
# vydany GitHub Actions workflowu BerriAI/project-releaser. Release notes
# LiteLLM od 1.106.x uvadeji presne tenhle prikaz.
#
# KDY: pred kazdou zmenou digestu (novy digest predej argumentem) a kdykoliv
# pro kontrolu nasazeneho stavu (bez argumentu se vezme z 03-quadlets.sh).
#
# KDE: kdekoliv, kde je cosign >= 2.x. Na stanici je v ~/.local/bin/cosign
# (v3.1.6 z github.com/sigstore/cosign/releases, overeny sha256 proti
# cosign_checksums.txt, 2026-11-27). Na brainu (Debian 13) je v archivu
# balik "cosign" 2.5.0 — nainstalovany neni.
#
# Podpis lezi v registru jako tag sha256-<digest>.sig (klasicky format),
# takze ho overi i cosign 2.x. Overuje se INDEX (multi-arch digest),
# tedy presne to, co je v Image=.
#
# Pouziti:
#     scripts/36-overit-podpis-litellm.sh                  # digest z 03-quadlets.sh
#     scripts/36-overit-podpis-litellm.sh sha256:e95a7389...
# Navratovy kod: 0 = podpis platny, 1 = neplatny/chybi, 2 = chyba behu.
# =====================================================================
set -uo pipefail

KOREN="$(cd "$(dirname "$0")/.." && pwd)"
IDENTITA="https://github.com/BerriAI/project-releaser/.github/workflows/release.yml@refs/heads/main"
VYDAVATEL="https://token.actions.githubusercontent.com"

COSIGN="$(command -v cosign || true)"
[ -z "$COSIGN" ] && [ -x "$HOME/.local/bin/cosign" ] && COSIGN="$HOME/.local/bin/cosign"
if [ -z "$COSIGN" ]; then
    echo "CHYBA: cosign neni nainstalovany (viz hlavicka skriptu)" >&2
    exit 2
fi

DIGEST="${1:-}"
if [ -z "$DIGEST" ]; then
    DIGEST="$(grep -oE '^Image=ghcr\.io/berriai/litellm@sha256:[0-9a-f]{64}$' \
                "$KOREN/scripts/03-quadlets.sh" | sed 's/.*@//')"
fi
if ! [[ "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "CHYBA: neplatny nebo nenalezeny digest: '$DIGEST'" >&2
    exit 2
fi

OBRAZ="ghcr.io/berriai/litellm@$DIGEST"
echo "Overuji $OBRAZ"
echo "  cosign:   $("$COSIGN" version 2>/dev/null | awk '/GitVersion/ {print $2}')"
echo "  identita: $IDENTITA"

if ! VYSTUP="$("$COSIGN" verify \
        --certificate-identity "$IDENTITA" \
        --certificate-oidc-issuer "$VYDAVATEL" \
        "$OBRAZ" 2>/dev/null)"; then
    echo "PODPIS NEPLATNY NEBO CHYBI - obraz NENASAZUJ" >&2
    exit 1
fi

# Shrnuti z JSONu: ktery digest je podepsany a z jakeho commitu workflowu.
printf '%s' "$VYSTUP" | python3 -c '
import json, sys
for s in json.load(sys.stdin):
    c, o = s["critical"], s.get("optional") or {}
    print("  podepsany digest: " + c["image"]["docker-manifest-digest"])
    print("  workflow commit:  " + o.get("githubWorkflowSha", "?"))
'
echo "PODPIS PLATNY"
