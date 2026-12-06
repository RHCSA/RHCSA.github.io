#!/bin/bash
# Objective 7: Deploy, configure, and maintain systems
# LAB: Configure a time service client with chrony, and set the time zone
# Host-machine terminal only: this machine is the NTP client.
# NOTE: prepare_lab starts a small NTP server for the lab: the systemd service
# rhcsa-lab-ntp, a Python script that answers on 127.0.0.123 (UDP port 123).
# It adds the name ntp.lab.example.com to /etc/hosts, and backs up
# /etc/chrony.conf, the chronyd state and the time zone. cleanup_lab puts them
# back, and removes the lab server and the /etc/hosts line.

IS_LAB=true
LAB_ID="chrony_time_client"

QUESTION="Configure the system as an NTP client of a time server with chrony, and set the time zone"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=5

# Not in /tmp: the state must stay if the student reboots during the lab
STATE_DIR="/var/tmp/.rhcsa_lab_chrony_time_client"
NTP_NAME="ntp.lab.example.com"
NTP_IP="127.0.0.123"
NTP_UNIT_FILE="/etc/systemd/system/rhcsa-lab-ntp.service"
HOSTS_MARK="# rhcsa_lab_chrony_time_client"
LAB_FILES="/root/chrony_sources.txt /root/timedatectl.txt"

# The state directory is safe to use: a real directory (not a link) that only root can write
_lab_state_ok() {
    [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" && "$(stat -c '%u %a' "$STATE_DIR" 2>/dev/null)" == "0 700" ]]
}

# The time zone that the student sets: prepare_lab selects one that is not the current zone
LAB_TZ="Asia/Tokyo"
_lab_tz=$(cat "$STATE_DIR/tz" 2>/dev/null)
_lab_state_ok && [[ "$_lab_tz" =~ ^[A-Za-z_]+/[A-Za-z_]+$ ]] && LAB_TZ=$_lab_tz

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="Configure chronyd as a client of the NTP server ntp.lab.example.com, with the option iburst. This server must be the only time source: comment out the pool line in /etc/chrony.conf"
TASK_1_ANSWER="A server line gives one NTP server, and a pool line gives a name with many servers. With iburst, chronyd sends 4 requests at the start, so that the first synchronization is fast. You can also edit /etc/chrony.conf with vim. If chronyc sources shows other sources later, for example from DHCP (sourcedir /run/chrony-dhcp), comment out that line too"
TASK_1_COMMAND_1="sed -i 's/^pool /#pool /' /etc/chrony.conf"
TASK_1_COMMAND_2="echo 'server ntp.lab.example.com iburst' >> /etc/chrony.conf"
TASK_1_COMMAND_3="grep -E '^(server|pool)' /etc/chrony.conf"

# Task 2
TASK_2_QUESTION="Restart chronyd, so that it uses the new configuration, and make sure that chronyd starts at each boot"
TASK_2_ANSWER="chronyd reads /etc/chrony.conf only when it starts. chronyd is the NTP service of RHEL: timedatectl set-ntp true also enables and starts it"
TASK_2_COMMAND_1="systemctl restart chronyd"
TASK_2_COMMAND_2="systemctl enable chronyd"

# Task 3
TASK_3_QUESTION="Verify that the system clock is synchronized with ntp.lab.example.com. Save the output of chronyc sources -v to /root/chrony_sources.txt"
TASK_3_ANSWER="In the first column, ^ means a server, and * means the source that chronyd uses now: the clock is synchronized with it. ? means that the server does not answer. The first synchronization can need some seconds. chronyc tracking shows the details of the synchronization"
TASK_3_COMMAND_1="chronyc sources -v > /root/chrony_sources.txt"
TASK_3_COMMAND_2="chronyc tracking"

# Task 4
TASK_4_QUESTION="Make sure that the NTP synchronization is on. Then save the output of timedatectl to /root/timedatectl.txt"
TASK_4_ANSWER="timedatectl set-ntp true turns on the NTP service (chronyd). In the output of timedatectl, System clock synchronized: yes means that chronyd synchronized the clock, and NTP service: active means that chronyd runs"
TASK_4_COMMAND_1="timedatectl set-ntp true"
TASK_4_COMMAND_2="timedatectl > /root/timedatectl.txt"

# Task 5
TASK_5_QUESTION="Set the time zone of the system to ${LAB_TZ}"
TASK_5_ANSWER="timedatectl set-timezone changes the link /etc/localtime, thus the change stays after a reboot. timedatectl list-timezones shows the valid names, and tzselect helps you to find a name. The time zone does not change the synchronization, because NTP uses UTC"
TASK_5_COMMAND_1="timedatectl list-timezones | grep ${LAB_TZ}"
TASK_5_COMMAND_2="timedatectl set-timezone ${LAB_TZ}"
TASK_5_COMMAND_3="timedatectl"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Remove the lab line. Writing with > keeps the file (and its SELinux label)
_lab_hosts_remove() {
    local rest
    grep -qF "$HOSTS_MARK" /etc/hosts 2>/dev/null || return 0
    rest=$(grep -vF "$HOSTS_MARK" /etc/hosts)
    printf '%s\n' "$rest" > /etc/hosts
}

# The NTP server of the lab: it answers each client request with the time of this machine, at stratum 8
_lab_write_server() {
    cat > "$STATE_DIR/ntp_server.py" <<'EOF'
import socket
import struct
import time

EPOCH = 2208988800


def ntp_time(t):
    s = int(t)
    return struct.pack("!II", (s + EPOCH) & 0xFFFFFFFF, int((t - s) * 4294967296.0) & 0xFFFFFFFF)


sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("127.0.0.123", 123))
while True:
    try:
        data, peer = sock.recvfrom(1024)
        received = time.time()
        if len(data) < 48 or data[0] & 7 != 3:
            continue
        version = (data[0] >> 3) & 7
        header = struct.pack("!BBBbII", (version << 3) | 4, 8, data[2], -20, 0, 0x100)
        sock.sendto(header + b"LOCL" + ntp_time(received - 16) + data[40:48]
                    + ntp_time(received) + ntp_time(time.time()), peer)
    except OSError:
        pass
EOF
    cat > "$NTP_UNIT_FILE" <<EOF
[Unit]
Description=NTP server of the RHCSA lab ($NTP_NAME on $NTP_IP)
After=network.target

[Service]
ExecStart=/usr/bin/python3 $STATE_DIR/ntp_server.py
Restart=on-failure
NoNewPrivileges=yes
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
ProtectSystem=strict
ProtectHome=yes
PrivateDevices=yes

[Install]
WantedBy=multi-user.target
EOF
}

# Stop the lab server, and put back chrony, the time zone and /etc/hosts (also after an unfinished run)
_lab_cleanup() {
    local tz
    if _lab_state_ok && [[ -f "$STATE_DIR/created" ]]; then
        systemctl disable --now rhcsa-lab-ntp.service &>/dev/null
        rm -f "$NTP_UNIT_FILE"
        systemctl daemon-reload &>/dev/null
        systemctl reset-failed rhcsa-lab-ntp.service &>/dev/null
        if [[ -f "$STATE_DIR/chrony.conf" ]]; then
            cp -f "$STATE_DIR/chrony.conf" /etc/chrony.conf
            restorecon /etc/chrony.conf &>/dev/null
        fi
        tz=$(cat "$STATE_DIR/tz_before" 2>/dev/null)
        [[ "$tz" =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ ]] && timedatectl set-timezone "$tz" &>/dev/null
        if [[ "$(cat "$STATE_DIR/chronyd_enabled" 2>/dev/null)" == "enabled" ]]; then
            systemctl enable chronyd &>/dev/null
        else
            systemctl disable chronyd &>/dev/null
        fi
        if [[ "$(cat "$STATE_DIR/chronyd_active" 2>/dev/null)" == "active" ]]; then
            systemctl restart chronyd &>/dev/null
        else
            systemctl stop chronyd &>/dev/null
        fi
    fi
    _lab_hosts_remove
    rm -f $LAB_FILES
    rm -rf "$STATE_DIR"
}

# The lab needs chrony and python3. The lab server needs the UDP port 123, and the name of the server must be free
check_prerequisites() {
    local found=""
    PREREQ_OK=true
    if ! command -v chronyc &>/dev/null || [[ ! -f /etc/chrony.conf ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the chrony package. Install it with dnf install -y chrony, then try again."
        return
    fi
    if ! command -v python3 &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs python3 for its NTP server. Install it with dnf install -y python3, then try again."
        return
    fi
    _lab_state_ok && [[ -f "$STATE_DIR/created" ]] && return
    [[ -e "$NTP_UNIT_FILE" ]] && found+=" the file $NTP_UNIT_FILE,"
    grep -vF "$HOSTS_MARK" /etc/hosts 2>/dev/null | grep -qiwF "$NTP_NAME" && found+=" the name $NTP_NAME in /etc/hosts,"
    ss -Hlun 2>/dev/null | awk '$4 ~ /:123$/ { f = 1 } END { exit !f }' && found+=" a program that uses the UDP port 123 (for example chronyd with an allow line in /etc/chrony.conf),"
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab starts an NTP server on $NTP_IP (UDP port 123) with the name $NTP_NAME. These are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    local tz z i
    _lab_cleanup
    mkdir -m 700 "$STATE_DIR" || return

    echo -e "  ${DIM}• Backing up /etc/chrony.conf, the chronyd state and the time zone...${RESET}"
    cp -a /etc/chrony.conf "$STATE_DIR/chrony.conf"
    systemctl is-enabled chronyd > "$STATE_DIR/chronyd_enabled" 2>/dev/null
    systemctl is-active chronyd > "$STATE_DIR/chronyd_active" 2>/dev/null
    tz=$(timedatectl show -p Timezone --value 2>/dev/null)
    echo "$tz" > "$STATE_DIR/tz_before"
    for z in Asia/Tokyo Europe/Paris; do
        [[ "$z" != "$tz" ]] && break
    done
    echo "$z" > "$STATE_DIR/tz"
    touch "$STATE_DIR/created"

    echo -e "  ${DIM}• Starting the lab NTP server ${NTP_NAME}...${RESET}"
    _lab_write_server
    systemctl daemon-reload &>/dev/null
    systemctl enable --now rhcsa-lab-ntp.service &>/dev/null
    echo "$NTP_IP $NTP_NAME $HOSTS_MARK" >> /etc/hosts
    rm -f $LAB_FILES
    for i in 1 2 3 4 5 6 7 8 9 10; do
        ss -Hlun 2>/dev/null | awk -v A="$NTP_IP:123" '$4 == A { f = 1 } END { exit !f }' && break
        sleep 0.5
    done
}

# Check task completion - sets TASK_STATUS array
check_tasks() {
    local sources
    sources=$(chronyc -n sources 2>/dev/null)

    # Task 0: chrony.conf has a server line for the lab server with iburst, and no other active source line
    if awk -v N="$NTP_NAME" -v I="$NTP_IP" '
            /^[[:space:]]*[#!;%]/ { next }
            $1 == "pool" || $1 == "peer" { bad = 1 }
            $1 == "server" {
                if (tolower($2) == N || $2 == I) { for (i = 3; i <= NF; i++) if ($i == "iburst") ok = 1 }
                else bad = 1
            }
            END { exit !(ok && !bad) }' /etc/chrony.conf 2>/dev/null; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: chronyd runs and starts at boot, and the running chronyd uses the lab server
    if [[ "$(systemctl is-enabled chronyd 2>/dev/null)" == "enabled" && "$(systemctl is-active chronyd 2>/dev/null)" == "active" ]] \
        && awk -v I="$NTP_IP" '$2 == I { f = 1 } END { exit !f }' <<< "$sources"; then
        TASK_STATUS[1]="true"
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: chronyd is synchronized with the lab server now, and the saved output shows it
    if awk -v I="$NTP_IP" '$1 == "^*" && $2 == I { f = 1 } END { exit !f }' <<< "$sources" \
        && awk -v N="$NTP_NAME" -v I="$NTP_IP" '$1 == "^*" && (tolower($2) == N || $2 == I) { f = 1 } END { exit !f }' \
            /root/chrony_sources.txt 2>/dev/null; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: the saved timedatectl output shows a synchronized clock and an active NTP service
    if grep -q 'System clock synchronized: yes' /root/timedatectl.txt 2>/dev/null \
        && grep -q 'NTP service: active' /root/timedatectl.txt 2>/dev/null; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: the time zone is the one of the task
    if [[ "$(timedatectl show -p Timezone --value 2>/dev/null)" == "$LAB_TZ" ]]; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Stopping the lab NTP server, and restoring chrony and the time zone...${RESET}"
    _lab_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
