#!/bin/bash
# Objective 6: Create and configure file systems
# LAB: Mount NFS shares now and at each boot (NFS client)
# Host-machine terminal only: this machine is the NFS client.
# NOTE: prepare_lab starts the NFS server nfsserver.lab.example.com in a
# container and adds its name to /etc/hosts. The NFS CLIENT LAB FRAMEWORK
# section at the end is the same in each lab_nfs_client_*.sh file.

IS_LAB=true
LAB_ID="nfs_client_mount"

QUESTION="Mount NFS shares from an NFS server, now and at each boot"
YOUTUBE_VIDEO="https://www.youtube.com/watch?v=Me6Y12-sux8"

# Lab configuration
LAB_TASK_COUNT=6

# Directories that the student creates. cleanup_lab removes the ones that were not there before the lab
LAB_PATHS="/mnt/nfs_client /nfs"
# Files that the student creates. prepare_lab and cleanup_lab remove them
LAB_FILES="/root/nfs_exports.txt /root/nfs_df.txt"
# Users that the student creates (name:UID). cleanup_lab deletes them
LAB_USERS=""
# true: prepare_lab stops autofs, because the student must start it
LAB_USES_AUTOFS=false

# =============================================================================
# TASK DEFINITIONS - Each task has question, answer, and command(s)
# =============================================================================

# Task 1
TASK_1_QUESTION="An NFS server is at nfsserver.lab.example.com. Install the NFS client tools on this machine. Then save the export list of the server to /root/nfs_exports.txt"
TASK_1_ANSWER="The nfs-utils package has the NFS client tools, for example mount.nfs and showmount. showmount -e asks the server for its export list. The first time that you start an NFS lab, the lab server can need 1 minute to start. If showmount shows an RPC error, wait some seconds and try again"
TASK_1_COMMAND_1="dnf install -y nfs-utils"
TASK_1_COMMAND_2="showmount -e nfsserver.lab.example.com"
TASK_1_COMMAND_3="showmount -e nfsserver.lab.example.com > /root/nfs_exports.txt"

# Task 2
TASK_2_QUESTION="Mount the export /srv/nfs_share of the server on /mnt/nfs_client. Do not make the mount persistent yet"
TASK_2_ANSWER="The mount point must exist before you mount. The source server:/directory tells mount that the file system is NFS. The client and the server agree on the NFS version (4.2)"
TASK_2_COMMAND_1="mkdir -p /mnt/nfs_client"
TASK_2_COMMAND_2="mount nfsserver.lab.example.com:/srv/nfs_share /mnt/nfs_client"
TASK_2_COMMAND_3="findmnt /mnt/nfs_client"

# Task 3
TASK_3_QUESTION="Make the mount of /mnt/nfs_client persistent: add a line to /etc/fstab, with the option defaults. Then test the line"
TASK_3_ANSWER="An NFS line in /etc/fstab has 6 fields: server:/directory, the mount point, the type nfs, the options, and 0 0 (no dump and no file system check). You can also add the line with vim. To test the line, unmount the share. Then mount -a mounts each line of /etc/fstab that is not mounted"
TASK_3_COMMAND_1="echo 'nfsserver.lab.example.com:/srv/nfs_share /mnt/nfs_client nfs defaults 0 0' >> /etc/fstab"
TASK_3_COMMAND_2="systemctl daemon-reload"
TASK_3_COMMAND_3="umount /mnt/nfs_client"
TASK_3_COMMAND_4="mount -a"

# Task 4
TASK_4_QUESTION="As root, write the text Hello from the NFS client to the file /mnt/nfs_client/my-file.txt. Then look at the owner of the file"
TASK_4_ANSWER="The server exports /srv/nfs_share with the default option root_squash. root_squash changes root of the client to the user nobody. Thus the new file belongs to nobody, not to root"
TASK_4_COMMAND_1="echo 'Hello from the NFS client' > /mnt/nfs_client/my-file.txt"
TASK_4_COMMAND_2="ls -l /mnt/nfs_client/my-file.txt"

# Task 5
TASK_5_QUESTION="The server also exports /share. Mount it on /nfs, now and at each boot. Use the option _netdev"
TASK_5_ANSWER="The option _netdev tells the system that the file system needs the network. Thus the system mounts it after the network starts. mount | grep nfs shows the NFS mounts and their options. To test the persistent mounts, you can reboot: the lab server starts again at boot"
TASK_5_COMMAND_1="mkdir -p /nfs"
TASK_5_COMMAND_2="echo 'nfsserver.lab.example.com:/share /nfs nfs _netdev 0 0' >> /etc/fstab"
TASK_5_COMMAND_3="systemctl daemon-reload"
TASK_5_COMMAND_4="mount -a"
TASK_5_COMMAND_5="mount | grep nfs"

# Task 6
TASK_6_QUESTION="Show the size and the use of the two NFS mounts. Save the output of df -h for the NFS file systems to /root/nfs_df.txt"
TASK_6_ANSWER="df -h shows all mounted file systems, and grep nfs keeps only the lines of the NFS mounts. df -h -t nfs4 gives the same lines with the header"
TASK_6_COMMAND_1="df -h | grep nfs > /root/nfs_df.txt"
TASK_6_COMMAND_2="cat /root/nfs_df.txt"

# =============================================================================
# LAB IMPLEMENTATION
# =============================================================================

# Check task completion - sets TASK_STATUS array
check_tasks() {
    # Task 0: the saved export list has the two exports of the server
    if grep -qE '^/srv/nfs_share[[:space:]]' /root/nfs_exports.txt 2>/dev/null \
        && grep -qE '^/share[[:space:]]' /root/nfs_exports.txt 2>/dev/null; then
        TASK_STATUS[0]="true"
    else
        TASK_STATUS[0]="false"
    fi

    # Task 1: /srv/nfs_share is mounted on /mnt/nfs_client (stays done when task 3 unmounts it)
    if _nfs_done 2 || _nfs_mounted /srv/nfs_share /mnt/nfs_client; then
        TASK_STATUS[1]="true"
        _nfs_set_done 2
    else
        TASK_STATUS[1]="false"
    fi

    # Task 2: an /etc/fstab line mounts it, and it is mounted now
    if _nfs_fstab_has /srv/nfs_share /mnt/nfs_client && _nfs_mounted /srv/nfs_share /mnt/nfs_client; then
        TASK_STATUS[2]="true"
    else
        TASK_STATUS[2]="false"
    fi

    # Task 3: my-file.txt is on the server with the text, and belongs to nobody (root_squash)
    if _nfs_server_file srv/nfs_share/my-file.txt 65534 'Hello from the NFS client'; then
        TASK_STATUS[3]="true"
    else
        TASK_STATUS[3]="false"
    fi

    # Task 4: /share on /nfs: an /etc/fstab line with _netdev, and mounted now
    if _nfs_fstab_has /share /nfs _netdev && _nfs_mounted /share /nfs; then
        TASK_STATUS[4]="true"
    else
        TASK_STATUS[4]="false"
    fi

    # Task 5: the saved df -h output has the two NFS mounts
    if _nfs_awk 'ok_src($1, "/srv/nfs_share") && $NF == "/mnt/nfs_client" { a = 1 }
            ok_src($1, "/share") && $NF == "/nfs" { b = 1 }
            END { exit !(a && b) }' /root/nfs_df.txt 2>/dev/null; then
        TASK_STATUS[5]="true"
    else
        TASK_STATUS[5]="false"
    fi
}

# =============================================================================
# NFS CLIENT LAB FRAMEWORK - the same code is in each lab_nfs_client_*.sh file.
# If you change it, change all these files.
# The NFS server runs in a container on this machine. This machine is the
# client. All NFS client labs use one state directory, so that each lab can
# remove what another NFS client lab left (for example, after the browser closed).
# The kernel NFS server cannot export the overlay root of a container. Thus the
# exports are in a directory of this machine, which the container has as
# /exports, and the server option rootdir=/exports adds /exports before each
# export path (the clients see /srv/nfs_share, the server uses /exports/srv/nfs_share).
# =============================================================================

NFS_SERVER="nfsserver.lab.example.com"
NFS_CONTAINER="rhcsa_lab_nfs_server"
NFS_BASE_IMAGE="rockylinux/rockylinux:10-ubi-init"
# The base image with nfs-utils. cleanup_lab makes it after the first run, so that the next start is fast
NFS_IMAGE="rhcsa_lab_nfs_server:latest"
NFS_NET="rhcsa_lab_nfs_net"
NFS_SUBNET="172.31.250.0/24"
NFS_IP="172.31.250.10"
# Not in /tmp: the state must stay if the student reboots during the lab
NFS_STATE="/var/tmp/.rhcsa_lab_nfs_client"
NFS_HOSTS_MARK="# rhcsa_lab_nfs_client"
NFS_AUTOFS_FILES="/etc/auto.master /etc/auto.nfs /etc/auto.direct /etc/auto.home"

# Runs in the container: install nfs-utils (first run only), write the exports, start the server.
# A new client database (nfsdcld) and a short grace time: new files do not wait 90 seconds after a start
NFS_SETUP='
for i in $(seq 1 60); do
    case "$(systemctl is-system-running 2>/dev/null)" in ""|offline|unknown) sleep 0.5 ;; *) break ;; esac
done
if ! rpm -q nfs-utils >/dev/null 2>&1; then
    dnf -y install nfs-utils >/dev/null 2>&1 || exit 1
    dnf clean all >/dev/null 2>&1
fi
mkdir -p /etc/nfs.conf.d
printf "[exports]\nrootdir=/exports\n[nfsd]\ngrace-time=10\n" > /etc/nfs.conf.d/rhcsa_lab.conf
systemctl stop nfs-server nfsdcld >/dev/null 2>&1
rm -f /var/lib/nfs/nfsdcld/main.sqlite /var/lib/nfs/nfsdcltrack/main.sqlite
cat > /etc/exports <<EOF
/srv/nfs_share *(rw,sync)
/share *(rw,sync)
/common *(rw,sync)
/home/tom *(rw,sync,no_root_squash)
/home/sam *(rw,sync,no_root_squash)
/nfs/home *(rw,sync,no_root_squash)
EOF
systemctl enable --now rpcbind nfs-server >/dev/null 2>&1
exportfs -ra >/dev/null 2>&1
exportfs -s 2>/dev/null | grep -q nfs_share && touch /run/rhcsa_nfs_ready
'

# awk function: ok_src(s, e) is true when s is <lab server>:<e>
NFS_AWK='function ok_src(s, e,   h, p) {
    h = s; sub(/:.*/, "", h); p = substr(s, length(h) + 2)
    if (p != "/") sub(/\/+$/, "", p)
    h = tolower(h)
    return (h == S1 || h == S2 || h == S3) && p == e
}'

# The state directory is safe to use: a real directory (not a link) that only root can write
_nfs_state_ok() {
    [[ -d "$NFS_STATE" && ! -L "$NFS_STATE" && "$(stat -c '%u %a' "$NFS_STATE" 2>/dev/null)" == "0 700" ]]
}

# The IP address of the lab server (prepare_lab saves it)
NFS_SERVER_IP=$NFS_IP
_nfs_state_ok && [[ -s "$NFS_STATE/server_ip" ]] && NFS_SERVER_IP=$(cat "$NFS_STATE/server_ip")

# awk with ok_src(). Usage: _nfs_awk [-v name=value]... 'program' [file]
_nfs_awk() {
    local opts=()
    while [[ "$1" == -v ]]; do
        opts+=(-v "$2")
        shift 2
    done
    awk -v S1="$NFS_SERVER" -v S2=nfsserver -v S3="$NFS_SERVER_IP" "${opts[@]}" "$NFS_AWK
$1" "${@:2}"
}

# The lab export $1 is mounted (NFS) on $2 now
_nfs_mounted() {
    findmnt -rn -o SOURCE,FSTYPE -M "$2" 2>/dev/null \
        | _nfs_awk -v E="$1" 'ok_src($1, E) && ($2 == "nfs" || $2 == "nfs4") { f = 1 } END { exit !f }'
}

# /etc/fstab mounts the lab export $1 on $2 (type nfs or nfs4), with each option in $3
_nfs_fstab_has() {
    sed 's/#.*//' /etc/fstab 2>/dev/null | _nfs_awk -v E="$1" -v M="$2" -v W="$3" '
        { m = $2; if (m != "/") sub(/\/+$/, "", m) }
        ok_src($1, E) && m == M && ($3 == "nfs" || $3 == "nfs4") {
            ok = 1; c = split(W, w, " "); n = split($4, o, ",")
            for (i = 1; i <= c; i++) { hit = 0; for (j = 1; j <= n; j++) if (o[j] == w[i]) hit = 1; if (!hit) ok = 0 }
            if (ok) f = 1
        }
        END { exit !f }'
}

# The autofs master map has the mount point $1 with the map file $2, and options that match the regex $3
_nfs_master_has() {
    cat /etc/auto.master /etc/auto.master.d/*.autofs 2>/dev/null | sed 's/#.*//' | awk -v P="$1" -v F="$2" -v R="$3" '
        { p = $1; if (p != "/" && p != "/-") sub(/\/+$/, "", p); m = $2; sub(/^file:/, "", m); if (m !~ /^\//) m = "/etc/" m }
        p == P && m == F { o = ""; for (i = 3; i <= NF; i++) o = o " " $i; if (R == "" || o ~ R) f = 1 }
        END { exit !f }'
}

# The autofs map file $1 has the key $2. It mounts the lab export $3, with each option in $4
_nfs_map_has() {
    sed 's/#.*//' "$1" 2>/dev/null | _nfs_awk -v K="$2" -v E="$3" -v W="$4" '
        { k = $1; if (k ~ /^\/./) sub(/\/+$/, "", k) }
        k == K {
            o = ""; s = $2
            if ($2 ~ /^-/) { o = substr($2, 2); s = $3 }
            ok = ok_src(s, E); n = split(o, a, ","); c = split(W, w, " ")
            for (i = 1; i <= c; i++) { hit = 0; for (j = 1; j <= n; j++) if (a[j] == w[i]) hit = 1; if (!hit) ok = 0 }
            if (ok) f = 1
        }
        END { exit !f }'
}

# The autofs map file $1 has a line for the key $2
_nfs_map_key() {
    sed 's/#.*//' "$1" 2>/dev/null | awk -v K="$2" '$1 == K { f = 1 } END { exit !f }'
}

# autofs starts at boot and runs now
_nfs_autofs_on() {
    [[ "$(systemctl is-enabled autofs 2>/dev/null)" == "enabled" && "$(systemctl is-active autofs 2>/dev/null)" == "active" ]]
}

# Use an autofs path, so that autofs mounts it (as when the student goes into it)
_nfs_visit() {
    timeout -k 1 5 ls "$1" &>/dev/null
}

# A file in the exports of the server: $1 = path under /exports, $2 = UID of the owner, $3 = text in the file
_nfs_server_file() {
    local f="$NFS_STATE/server/$1"
    [[ -f "$f" && "$(stat -c %u "$f" 2>/dev/null)" == "$2" ]] || return 1
    [[ -z "$3" ]] || grep -qF "$3" "$f"
}

# Task $1 was done in an earlier check (a later task can change what it checks)
_nfs_done() {
    _nfs_state_ok && [[ -f "$NFS_STATE/done_$1" ]]
}

_nfs_set_done() {
    _nfs_state_ok && touch "$NFS_STATE/done_$1"
}

# The exports (/exports in the container). Mode 755 on the directories above the
# exports: NFSv4 clients go through them as the user nobody
_nfs_server_data() {
    local d="$NFS_STATE/server" u id
    mkdir -p "$d"/srv/nfs_share "$d"/share "$d"/common "$d"/home/tom "$d"/home/sam "$d"/nfs/home/tom "$d"/nfs/home/sam
    chmod 755 "$d" "$d"/srv "$d"/home "$d"/nfs "$d"/nfs/home
    chown 65534:65534 "$d"/srv/nfs_share "$d"/share "$d"/common
    chmod 755 "$d"/srv/nfs_share "$d"/share "$d"/common
    echo "This file is on the NFS server" > "$d"/common/common_info.txt
    for u in tom:1010 sam:1020; do
        id=${u#*:}
        u=${u%:*}
        cp -a /etc/skel/. "$d/home/$u/"
        cp -a /etc/skel/. "$d/nfs/home/$u/"
        chown -R "$id:$id" "$d/home/$u" "$d/nfs/home/$u"
        chmod 700 "$d/home/$u" "$d/nfs/home/$u"
    done
}

# Start the server container (fixed IP address on a lab network, or the default network if that fails)
_nfs_server_start() {
    local image="$NFS_BASE_IMAGE" net=() args
    docker image inspect "$NFS_IMAGE" &>/dev/null && image="$NFS_IMAGE"
    docker network create --subnet "$NFS_SUBNET" "$NFS_NET" &>/dev/null && net=(--network "$NFS_NET" --ip "$NFS_IP")
    # --privileged and the cgroup mount: systemd runs as PID 1. --restart: the server starts again when this machine reboots
    args=(-d --name "$NFS_CONTAINER" --hostname "$NFS_SERVER" --privileged --cgroupns=host --restart unless-stopped
        -v /sys/fs/cgroup:/sys/fs/cgroup:rw -v "$NFS_STATE/server:/exports")
    if ! docker run "${args[@]}" "${net[@]}" "$image" /usr/sbin/init &>/dev/null; then
        docker rm -f "$NFS_CONTAINER" &>/dev/null
        docker run "${args[@]}" "$image" /usr/sbin/init &>/dev/null || return 1
    fi
    # In the background: the first run installs nfs-utils, which can take longer than prepare_lab can wait
    docker exec -d "$NFS_CONTAINER" bash -c "$NFS_SETUP" &>/dev/null
    docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$NFS_CONTAINER" > "$NFS_STATE/server_ip" 2>/dev/null
}

# Wait until the server exports its directories, or until the bash time SECONDS is $1
_nfs_server_wait() {
    while (( SECONDS < $1 )); do
        docker exec "$NFS_CONTAINER" test -e /run/rhcsa_nfs_ready &>/dev/null && return 0
        sleep 1
    done
    return 1
}

_nfs_server_remove() {
    if docker container inspect "$NFS_CONTAINER" &>/dev/null; then
        if ! docker image inspect "$NFS_IMAGE" &>/dev/null && docker exec "$NFS_CONTAINER" rpm -q nfs-utils &>/dev/null; then
            docker commit "$NFS_CONTAINER" "$NFS_IMAGE" &>/dev/null
        fi
        docker rm -f "$NFS_CONTAINER" &>/dev/null
    fi
    docker network rm "$NFS_NET" &>/dev/null
}

_nfs_hosts_add() {
    local ip
    ip=$(cat "$NFS_STATE/server_ip" 2>/dev/null)
    [[ -n "$ip" ]] && echo "$ip $NFS_SERVER nfsserver $NFS_HOSTS_MARK" >> /etc/hosts
}

# Remove the lab line. Writing with > keeps the file (and its SELinux label)
_nfs_hosts_remove() {
    local rest
    grep -qF "$NFS_HOSTS_MARK" /etc/hosts 2>/dev/null || return 0
    rest=$(grep -vF "$NFS_HOSTS_MARK" /etc/hosts)
    printf '%s\n' "$rest" > /etc/hosts
}

# Unmount the NFS mounts from the lab server, and the autofs mounts on lab directories.
# Do this before the server stops: a mount from a stopped server can block commands
_nfs_umount_all() {
    local tgt src host p
    while read -r tgt src; do
        host=${src%%:*}
        case "${host,,}" in
            "$NFS_SERVER" | nfsserver | "$NFS_IP" | "$NFS_SERVER_IP") umount -f -l "$tgt" &>/dev/null ;;
        esac
    done < <(findmnt -rn -t nfs,nfs4 -o TARGET,SOURCE 2>/dev/null)
    if _nfs_state_ok && [[ -f "$NFS_STATE/absent" ]]; then
        while read -r p; do
            [[ "$p" == /?* ]] && findmnt -rn -o FSTYPE -M "$p" 2>/dev/null | grep -qx autofs && umount -l "$p" &>/dev/null
        done < "$NFS_STATE/absent"
    fi
}

# Remove the master map lines that use a lab map file (when autofs was not installed before the lab)
_nfs_strip_master() {
    local rest
    rest=$(awk '{ m = $2; sub(/^file:/, "", m); sub(/.*\//, "", m) }
        !($1 !~ /^#/ && (m == "auto.nfs" || m == "auto.direct" || m == "auto.home"))' "$1")
    printf '%s\n' "$rest" > "$1"
}

# Save what the lab changes. cleanup_lab puts it back
_nfs_save_state() {
    local f p u
    cp -f /etc/fstab "$NFS_STATE/fstab"
    mkdir -p "$NFS_STATE/backup"
    for f in $NFS_AUTOFS_FILES; do
        [[ -f "$f" ]] && cp -a "$f" "$NFS_STATE/backup/"
    done
    [[ -d /etc/auto.master.d ]] && cp -a /etc/auto.master.d "$NFS_STATE/backup/"
    systemctl is-enabled autofs > "$NFS_STATE/autofs_enabled" 2>/dev/null
    systemctl is-active autofs > "$NFS_STATE/autofs_active" 2>/dev/null
    : > "$NFS_STATE/absent"
    for p in $LAB_PATHS; do
        [[ -e "$p" ]] || echo "$p" >> "$NFS_STATE/absent"
    done
    : > "$NFS_STATE/users"
    for u in $LAB_USERS; do
        id "${u%%:*}" &>/dev/null || echo "${u%%:*}" >> "$NFS_STATE/users"
    done
    printf '%s\n' $LAB_FILES > "$NFS_STATE/files"
    rm -f $LAB_FILES
    if [[ "$LAB_USES_AUTOFS" == true ]]; then
        systemctl disable --now autofs &>/dev/null
    fi
}

# Put back the files, autofs, the users and the directories as they were before the lab
_nfs_restore_state() {
    local f b u p
    [[ -f "$NFS_STATE/fstab" ]] && cp -f "$NFS_STATE/fstab" /etc/fstab
    for f in $NFS_AUTOFS_FILES; do
        b="$NFS_STATE/backup/${f##*/}"
        if [[ -f "$b" ]]; then
            cp -f "$b" "$f"
        elif [[ "$f" == /etc/auto.master ]]; then
            [[ -f "$f" ]] && _nfs_strip_master "$f"
        else
            rm -f "$f"
        fi
    done
    if [[ -d /etc/auto.master.d ]]; then
        for f in /etc/auto.master.d/*; do
            [[ -e "$f" && ! -e "$NFS_STATE/backup/auto.master.d/${f##*/}" ]] && rm -f "$f"
        done
        [[ -d "$NFS_STATE/backup/auto.master.d" ]] && cp -af "$NFS_STATE/backup/auto.master.d/." /etc/auto.master.d/
    fi
    restorecon -R /etc/fstab $NFS_AUTOFS_FILES /etc/auto.master.d &>/dev/null
    systemctl daemon-reload &>/dev/null
    if rpm -q autofs &>/dev/null; then
        if [[ "$(cat "$NFS_STATE/autofs_enabled" 2>/dev/null)" == "enabled" ]]; then
            systemctl enable autofs &>/dev/null
        else
            systemctl disable autofs &>/dev/null
        fi
        [[ "$(cat "$NFS_STATE/autofs_active" 2>/dev/null)" == "active" ]] && systemctl start autofs &>/dev/null
    fi
    if [[ -f "$NFS_STATE/users" ]]; then
        while read -r u; do
            [[ -n "$u" ]] && id "$u" &>/dev/null || continue
            pkill -KILL -u "$u" &>/dev/null
            userdel -f -r "$u" &>/dev/null
        done < "$NFS_STATE/users"
    fi
    if [[ -f "$NFS_STATE/absent" ]]; then
        while read -r p; do
            [[ "$p" == /?* && -e "$p" ]] || continue
            mountpoint -q "$p" || rm -rf "$p"
        done < "$NFS_STATE/absent"
    fi
    if [[ -f "$NFS_STATE/files" ]]; then
        while read -r p; do
            [[ "$p" == /?* ]] && rm -f "$p"
        done < "$NFS_STATE/files"
    fi
}

# Remove all that an NFS client lab made (also after an unfinished run of an NFS client lab)
_nfs_cleanup() {
    local state=false
    _nfs_state_ok && state=true
    # When autofs stops, it unmounts its NFS mounts
    $state && timeout 10 systemctl stop autofs &>/dev/null
    _nfs_umount_all
    $state && _nfs_restore_state
    _nfs_hosts_remove
    rm -f $LAB_FILES
    _nfs_server_remove
    rm -rf "$NFS_STATE"
}

# Docker, the image and the kernel NFS server must be on this machine. The lab must not
# delete users that it did not make, and /etc/hosts must not have the server name already
check_prerequisites() {
    local found="" known="" names="" u
    PREREQ_OK=true
    if ! docker info &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab runs the NFS server in a Docker container, but Docker does not run on this machine. Run sudo rhcsa to install the simulator again, then try again."
        return
    fi
    if ! docker image inspect "$NFS_IMAGE" &>/dev/null && ! docker image inspect "$NFS_BASE_IMAGE" &>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="The container image $NFS_BASE_IMAGE is not on this machine. Run sudo rhcsa to install the simulator again, then try again."
        return
    fi
    if ! modinfo nfsd &>/dev/null && ! grep -qw nfsd /proc/filesystems 2>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the nfsd kernel module on this machine, because the server container uses the NFS server of the kernel. The module was not found."
        return
    fi
    if ! modinfo nfsv4 &>/dev/null && ! grep -qw nfs4 /proc/filesystems 2>/dev/null; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab needs the nfsv4 kernel module (the NFS client) on this machine. The module was not found."
        return
    fi
    if grep -vF "$NFS_HOSTS_MARK" /etc/hosts 2>/dev/null | grep -qiwF "$NFS_SERVER"; then
        found+=" the name $NFS_SERVER in /etc/hosts,"
    fi
    _nfs_state_ok && known=$(cat "$NFS_STATE/users" 2>/dev/null)
    for u in $LAB_USERS; do
        names+="${names:+, }${u%%:*} (UID ${u##*:})"
        grep -qx "${u%%:*}" <<< "$known" && continue
        if id "${u%%:*}" &>/dev/null; then
            found+=" the user ${u%%:*},"
        elif getent passwd "${u##*:}" &>/dev/null; then
            found+=" the UID ${u##*:},"
        fi
    done
    if [[ -n "$found" ]]; then
        PREREQ_OK=false
        PREREQ_MESSAGE="This lab adds the name $NFS_SERVER to /etc/hosts.${names:+ In the lab, you create the users $names, and the end of the lab deletes them.} These are already on this machine:${found%,}. Remove them or use another machine, then try again."
    fi
}

# Prepare the lab environment
prepare_lab() {
    echo -e "  ${DIM}• Removing what an earlier NFS lab left...${RESET}"
    _nfs_cleanup
    mkdir -m 700 "$NFS_STATE" || return

    echo -e "  ${DIM}• Backing up /etc/fstab and the autofs files...${RESET}"
    _nfs_save_state

    echo -e "  ${DIM}• Starting the NFS server ${NFS_SERVER} in a container...${RESET}"
    modprobe nfsd &>/dev/null
    _nfs_server_data
    _nfs_server_start
    _nfs_hosts_add

    echo -e "  ${DIM}• Waiting for the NFS server...${RESET}"
    _nfs_server_wait 50
}

# Cleanup the lab environment before exit
cleanup_lab() {
    echo -e "  ${DIM}• Unmounting the NFS shares, restoring the files and removing the server...${RESET}"
    _nfs_cleanup
    echo -e "  ${GREEN}✓ Lab environment cleaned up${RESET}"
    sleep 1
}
