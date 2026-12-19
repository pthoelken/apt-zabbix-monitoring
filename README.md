# apt-zabbix-monitoring

This project provides a simple way to monitor available Debian/Ubuntu package updates (including security updates) with **Zabbix 7.0 LTS and newer**. It installs the required configuration files for the Zabbix Agent2 and apt periodic jobs, and provides a ready-to-use Zabbix template.

---

## 🚀 Installation

Run the following command on your Debian/Ubuntu host:

```bash
wget https://raw.githubusercontent.com/pthoelken/apt-zabbix-monitoring/refs/heads/main/install.sh -O install_apt_zabbix_monitoring.sh ; bash install_apt_zabbix_monitoring.sh ;
```

The script will:

1. Check that the required packages are installed: `git` and the reboot flag provider (`reboot-notifier` on Debian, `update-notifier-common` on Ubuntu).
   Missing packages are listed and you are asked whether to install them. Answering *no* (or running without a terminal) aborts the installation, because the packages are required.
   Note: `reboot-notifier` pulls in `mailx` and a mail server and sends a daily mail to `root` while a reboot is pending (see `/etc/default/reboot-notifier`).
2. Clone this repository into `/tmp`.
3. Copy:
   - `zabbix_agentd.d/apt-updates.conf` → `/etc/zabbix/zabbix_agent2.d/apt-updates.conf`
   - `apt.conf.d/02periodic` → `/etc/apt/apt.conf.d/02periodic`
   - `scripts/apt-status.sh` → `/etc/zabbix/scripts/apt-status.sh`
4. Restart the Zabbix Agent2 service and verify that it is running.
5. Clean up all temporary files.

All operations are logged in the format:

```
SUCCESS | YYYY-MM-DD HH:MM:SS | message
ERROR   | YYYY-MM-DD HH:MM:SS | message
```

with green/red color highlighting.

---

## 📦 Zabbix Template

After installation, you must import the template:

1. Go to **Data collection → Templates**.
2. Click **Import**.
3. Select the file [`templates/apt-update_template_7.yaml`](templates/apt-update_template_7.yaml).
4. Attach the template to your host(s).

---

## ✅ What you get

- Automatic detection of available Debian/Ubuntu updates
- Differentiation between **security updates** and **non-security updates**
- Ready-to-use template for Zabbix 7.0 LTS and newer
- Minimal system overhead: one apt simulation run per interval (`apt.status`), all counters are dependent items
- No false zeros: if apt fails, the items become *unsupported* and a "No APT update data" trigger fires
- Alert when the package lists are older than 2 days (counters would be outdated)
- Ubuntu phased updates are counted as available

---

## 📝 Requirements

- Debian/Ubuntu with `apt-get`
- Zabbix Agent2 installed and running
- `git` and `reboot-notifier` (Debian) / `update-notifier-common` (Ubuntu) – the installer offers to install them
- Zabbix Server 7.0+ (item timeouts are set in the template)

---

## 📂 Repository structure

```
├── install.sh                   # Installation script
├── scripts/apt-status.sh        # Collects all counters as JSON
├── zabbix_agentd.d/apt-updates.conf
├── apt.conf.d/02periodic
└── templates/
    └── apt-update_template_7.yaml
```

---

## 📖 Usage

Once the template is attached to your host, Zabbix will start collecting:

- Number of available **security updates**
- Number of available **non-security updates**
- Non-security updates that need `dist-upgrade` (e.g. new kernels)
- Packages removable via `autoremove`, pending reboot, age of package lists

You can then build triggers, graphs, or dashboards on top of this data.

---

## ⚡ Example Zabbix Item

The agent provides one key, `apt.status`, returning JSON:

```json
{"security":4,"updates":0,"dist_upgrade":0,"autoremove":0,"reboot":0,"lists_age":120}
```

The template splits it into the items `apt.security`, `apt.updates`, `apt.dist-upgrade`, `apt.autoremove`, `apt.reboot` and `apt.lists-age`.
Update interval of `apt.status` can be adjusted as needed (default: every 300s).

> Upgrading from an older version: run `install.sh` **and** re-import the template. The old per-item agent keys no longer exist.

---

## 🧹 Uninstallation

To remove the integration, simply delete:

- `/etc/zabbix/zabbix_agent2.d/apt-updates.conf`
- `/etc/apt/apt.conf.d/02periodic`
- `/etc/zabbix/scripts/apt-status.sh`

and remove the template from Zabbix.

---
