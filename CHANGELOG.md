# Changelog

Each release is a git tag, `vX.Y.Z`. Issue numbers refer to this repo unless they name another.

## Unreleased

- **`AGENT_RECON_SERVICE_PREFIX` sets the default service prefix** (smslavin/mcp-aggregator#30). The `-ServicePrefix` default, `"AVEVA Agent Recon"`, was written into every installer and uninstaller across six repos, so a site with another prefix had to pass it to each one. They now read the machine environment variable `AGENT_RECON_SERVICE_PREFIX` first; unset, nothing changes, and `-ServicePrefix` still wins over it.

## 0.4.3

- **The bind helper is one shared file** (graccess-mcp#186). graccess-mcp, mes-mcp, mqtt-mcp and opcua-mcp each kept their own copy of the code that refuses a wildcard bind and sets the Host-header guard, differing only in the setting's name, so a fix to this guard meant four separate edits. Each repo now has the same `bind.py`, byte for byte, which takes the setting's name (`MQTT_MCP_BIND_HOST` here); a test in each repo pins its hash and fails if one copy changes alone. No behaviour change.

## 0.4.2

- **A remote install no longer stops on a correctly firewalled machine.** `install_service.ps1 -BindHost` checks that Windows Firewall blocks inbound on every profile in use. When none was open, or exactly one, PowerShell failed in that check with "The property 'Count' cannot be found", so the install stopped on a machine set up as the README asks; graccess-mcp's installer runs this one on a remote install, so it stopped there too. `tests/test_firewall_script.py` runs the check in Windows PowerShell and pwsh (the same fix as smslavin/mes-mcp#181).

## 0.4.1

- **A first install works again.** `install_service.ps1` read the existing service's settings in a way that `Set-StrictMode` turns into an error when there is no service yet, so an install on a new machine, or under a new `-ServicePrefix`, stopped before installing anything.
- **The installer refuses to install beside an older install** (#15). With `AVEVA Demo MqttMCP` still there, stopped or set to start later, it installed `AVEVA Agent Recon MqttMCP` beside it; after a reboot whichever started first won, and NSSM restarted the other every 60 s. Before changing anything, it now refuses while the service exists under another `-ServicePrefix`, and gives the command that removes it. It also refuses while anything but the service itself holds the port, and names the process and its service. The check, `scripts/ServiceConflicts.ps1`, is the same file in mes-mcp, graccess-mcp, opcua-mcp, agent-chat-ui and mcp-aggregator.
- **graccess-mcp's installer calls `install_service.ps1`** (smslavin/graccess-mcp#172) instead of defining MqttMCP itself, so this script is the service's one definition.
- **Log lines carry timestamps.** The service sets NSSM's `AppTimestampLog`, as graccess-mcp's services do.

## 0.4.0

Remote installs must add `-SiteAddress <SITE_IP>` the first time.

- **A remote `-BindHost` now needs `-SiteAddress` and a working firewall** (#12), as in graccess-mcp, mes-mcp and opcua-mcp. Before changing anything, `install_service.ps1` stops unless Windows Firewall is on, with inbound blocked by default, for every network profile in use; `-AcceptOpenFirewall` installs anyway, with a warning, where a network firewall already admits only the site's machine. It then creates the rule from the site's address (firewall group `<ServicePrefix> mqtt-mcp`) instead of printing it, and `uninstall_service.ps1` removes it. A re-run without `-SiteAddress` reuses the rule's addresses. Remote installs must add `-SiteAddress <SITE_IP>` the first time.

## 0.3.0

- **Serves a site on another machine** (#9). `MQTT_MCP_BIND_HOST` (default `127.0.0.1`) sets the address the server listens on, and `install_service.ps1 -BindHost <address>` sets it on the service. With an address other than loopback, only requests whose `Host` is that address or loopback get through (others get `421`), and the installer prints a firewall rule to add. A wildcard such as `0.0.0.0` is refused.
- **Services are named `AVEVA Agent Recon …`**, not `AVEVA Demo …`. Both scripts take `-ServicePrefix`; remove an older install with `.\uninstall_service.ps1 -ServicePrefix AVEVA Demo` before installing. Re-installing under the new name doesn't find the old service's port, so pass `-Port` (8003 on the Skytap VM).
- **`uninstall_service.ps1` removes the service** (found upgrading the Skytap VM). It passed the name unquoted, so nssm got `AVEVA`, removed nothing, and the script still said "AVEVA Demo MqttMCP removed." It now passes the name as one argument and fails with nssm's exit code if the service is still there.

## 0.2.0

Breaking: tool names and results changed. The galaxy site plugin in smslavin/graccess-mcp needs its matching release.

- **Scans no longer freeze the cache** (#1). `scan_topics` listens on a short-lived client of its own. Before, a scan on the persistent subscription's filter (both default to `#`) unsubscribed it, and while it ran its callback kept the cache from updating, so every later read served values from scan time as current. Concurrent scans no longer end each other.
- **Values carry their age; the cache is bounded** (#2). Each value has `received_at` and `age_s`, and every result has `broker`: whether it's connected, when the newest message arrived, how many topics are cached, and how many messages were dropped. The cache holds at most `MQTT_MAX_TOPICS` topics (default 10000) and cuts payloads over 2000 characters. Tools copy the cache instead of deep-copying the tree under the lock paho's thread needs. `duration_seconds` is clamped to 1-30; a negative one used to crash.
- **Failures are tool errors** (#3). Nothing heard yet, an unknown topic, a read where no topic has a value, a scan that hears nothing, an invalid filter and an unreachable broker all raise, so the client sees `isError` instead of a cached, audited "success".
- **Shared verbs with opcua-mcp, structured output** (#5). `browse_topics(topic_path="")` replaces `list_topics` and `list_subtopics`; `browse_topic_tree(topic_path="")` replaces `get_full_topic_tree` and can start below a topic; `read_topics(topic_paths)` replaces `read_topic_value`. Every tool returns structured content; `scan_topics` returns a flat, sorted topic list like the others instead of its own nested JSON.
- **Tests and pinned dependencies** (#4). `requirements.txt` pins exact versions; `tests/` runs every tool against an amqtt broker, including the scan regression from #1; CI runs them on Python 3.11 and 3.13.
- The feed starts when `server.py` runs, not when it's imported.

## 0.1.0

- **Its own repo.** mqtt-mcp moved out of smslavin/mcp-servers, with its history, so it can be versioned and tagged. The code is unchanged from mcp-servers c37ae66.
- Already there before the move: tools declared read-only, a broker connection that retries, and an installer that keeps the service's port (smslavin/mcp-servers#7).
