# dockr-update
# compose-safe-updater

A safe, automated Docker Compose update script for Windows, featuring health checks, rollback support, and clean logging.

This PowerShell script updates all containers in a Docker Compose project with minimal downtime, automatic rollback, and quiet, readable logs. It is designed for Windows homelab setups using Docker Desktop and Windows Task Scheduler.

---

## 🚀 Features

- **Automated container updates**
- **Rollback on failure**
- **Health checks (pre-update, post-update, post-rollback)**
- **Clean logging (no Docker layer/extract spam)**
- **Log rotation (5 MB max, old logs automatically removed)**
- **Digest-pinned image support**
- **Windows & PowerShell friendly**

---

## 🗂 Directory Structure

```
C:\docker\
│  Update-DockerCompose.ps1
│  update-log.txt
│  docker-compose.yml
```

---

## ⚙️ Installation

1. Place `Update-DockerCompose.ps1` in:

```
C:\docker\
```

2. Ensure `docker-compose.yml` is located in the same directory.

3. Run the script manually once:

```powershell
C:\docker\Update-DockerCompose.ps1
```

4. Check `update-log.txt` for a clean run:
   - Images backed up  
   - Containers stopped  
   - Images pulled  
   - Containers recreated  
   - Health checks passed  

---

## 📅 Scheduling Weekly Updates (Recommended)

Use **Windows Task Scheduler**:

1. Open **Task Scheduler** → **Create Task**
2. **General**
   - Name: `Docker Weekly Update`
   - Run whether user is logged on or not
   - Run with highest privileges
3. **Triggers**
   - Weekly → choose a day/time
4. **Actions**
   - Program:
     ```
     powershell.exe
     ```
   - Arguments:
     ```
     -ExecutionPolicy Bypass -File "C:\docker\Update-DockerCompose.ps1"
     ```
   - Start in:
     ```
     C:\docker
     ```
5. Save → enter your password

---

## 🧪 Update Workflow

1. Rotate logs  
2. Backup tag-based images  
3. Pre-update health check  
4. Stop containers  
5. Pull new images (quiet)  
6. Recreate containers  
7. Post-update health check  
8. If unhealthy:  
   - Restore backups  
   - Recreate containers  
   - Re-check health  
9. Clean unused images  
10. Log completion  

---

## 📝 Log Example

```
[2025-11-20 09:56:34] Backed up 13 image(s) for rollback.
[2025-11-20 09:56:34] Containers stopped.
[2025-11-20 09:56:42] Images pulled.
[2025-11-20 09:56:54] Containers started.
[2025-11-20 09:56:54] All containers report healthy.
[2025-11-20 09:57:13] ===== Update Completed Successfully =====
```

---

## 🔒 License

This project is licensed under the **MIT License**.

---

## 🙌 Contributions

Contributions and feature ideas are welcome, including:

- Multi-directory support  
- Linux compatibility  
- Notification integrations (Discord/Slack/Email)  
- GUI wrapper  

Feel free to open issues or submit PRs.

---

## 💬 Support

If you encounter issues with rollback, health checks, Docker Desktop, or Windows Task Scheduler, open an issue in the repository.
