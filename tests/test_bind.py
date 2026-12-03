"""Serving another machine (mqtt-mcp#9): MQTT_MCP_BIND_HOST and the Host-header guard."""

import httpx2
import pytest

import server


async def _status(bind: str, host_header: str) -> int:
    """POST /messages/ with no session: 421 if the Host guard refuses it, else 400 (no session_id)."""
    app = server.mcp.sse_app(**server.bind_settings(bind))
    async with httpx2.AsyncClient(transport=httpx2.ASGITransport(app=app), base_url="http://x") as client:
        resp = await client.post("/messages/", content=b"{}",
                                 headers={"Host": host_header, "Content-Type": "application/json"})
    return resp.status_code


@pytest.mark.parametrize("bind,host_header,status", [
    ("10.1.2.3", "10.1.2.3:8001", 400),       # the address the other machine dials
    ("10.1.2.3", "127.0.0.1:8001", 400),      # a local caller still works
    ("10.1.2.3", "evil.example:8001", 421),   # DNS rebinding: refused
    ("127.0.0.1", "10.1.2.3:8001", 421),      # loopback keeps mcp's localhost-only guard
    ("127.0.0.1", "localhost:8001", 400),
    ("fd00::5", "[fd00::5]:8001", 400),
])
async def test_the_host_guard_allows_the_bind_address_and_loopback(bind, host_header, status):
    assert await _status(bind, host_header) == status


def test_default_is_loopback():
    assert server.bind_settings("") == {"host": "127.0.0.1"}
    assert server.bind_settings("  ") == {"host": "127.0.0.1"}


@pytest.mark.parametrize("wildcard", ["0.0.0.0", "::", "*"])
def test_a_wildcard_bind_is_refused(wildcard):
    with pytest.raises(SystemExit, match="not a wildcard"):
        server.bind_settings(wildcard)
