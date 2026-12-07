// LD_PRELOAD shim for qbusMqttGw: unicast controller discovery.
//
// The gateway discovers controllers by broadcasting to 255.255.255.255 on UDP 30718
// (Lantronix XPort discovery) and 30700. Broadcasts don't leave the local L2 network,
// so controllers behind a router are never found. This shim rewrites those broadcasts
// into unicast datagrams to each address in QBUS_DISCOVERY_TARGETS (comma or space
// separated IPv4 addresses). Controllers answer the sender directly, so the gateway
// processes the replies as if they were answers to its broadcast.
//
// All other traffic is passed through unchanged. Without QBUS_DISCOVERY_TARGETS the
// shim does nothing.
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dlfcn.h>
#include <errno.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>

#define MAX_TARGETS 256

static struct in_addr targets[MAX_TARGETS];
static int target_count;
static pthread_once_t init_once = PTHREAD_ONCE_INIT;
static ssize_t (*real_sendto)(int, const void *, size_t, int, const struct sockaddr *, socklen_t);
static ssize_t (*real_sendmsg)(int, const struct msghdr *, int);

static void init(void) {
    real_sendto = dlsym(RTLD_NEXT, "sendto");
    real_sendmsg = dlsym(RTLD_NEXT, "sendmsg");

    const char *env = getenv("QBUS_DISCOVERY_TARGETS");
    if (env == NULL) {
        return;
    }
    char *copy = strdup(env);
    if (copy == NULL) {
        return;
    }
    char *save = NULL;
    for (char *token = strtok_r(copy, ", ", &save); token != NULL && target_count < MAX_TARGETS;
         token = strtok_r(NULL, ", ", &save)) {
        if (inet_pton(AF_INET, token, &targets[target_count]) == 1) {
            target_count++;
        }
    }
    free(copy);
}

static int is_discovery_broadcast(const void *addr, socklen_t len) {
    if (addr == NULL || len < (socklen_t)sizeof(struct sockaddr_in)) {
        return 0;
    }
    const struct sockaddr_in *in = addr;
    if (in->sin_family != AF_INET || in->sin_addr.s_addr != htonl(INADDR_BROADCAST)) {
        return 0;
    }
    unsigned port = ntohs(in->sin_port);
    return port == 30718 || port == 30700;
}

ssize_t sendto(int fd, const void *buf, size_t len, int flags, const struct sockaddr *to, socklen_t tolen) {
    pthread_once(&init_once, init);
    if (target_count == 0 || !is_discovery_broadcast(to, tolen)) {
        return real_sendto(fd, buf, len, flags, to, tolen);
    }
    struct sockaddr_in dst;
    memcpy(&dst, to, sizeof(dst));
    ssize_t result = -1;
    int error = 0;
    for (int i = 0; i < target_count; i++) {
        dst.sin_addr = targets[i];
        ssize_t sent = real_sendto(fd, buf, len, flags, (const struct sockaddr *)&dst, sizeof(dst));
        if (sent >= 0) {
            result = sent;
        } else {
            error = errno;
        }
    }
    if (result < 0) {
        errno = error;
    }
    return result;
}

ssize_t sendmsg(int fd, const struct msghdr *msg, int flags) {
    pthread_once(&init_once, init);
    if (target_count == 0 || msg == NULL || !is_discovery_broadcast(msg->msg_name, msg->msg_namelen)) {
        return real_sendmsg(fd, msg, flags);
    }
    struct sockaddr_in dst;
    memcpy(&dst, msg->msg_name, sizeof(dst));
    struct msghdr unicast = *msg;
    unicast.msg_name = &dst;
    unicast.msg_namelen = sizeof(dst);
    ssize_t result = -1;
    int error = 0;
    for (int i = 0; i < target_count; i++) {
        dst.sin_addr = targets[i];
        ssize_t sent = real_sendmsg(fd, &unicast, flags);
        if (sent >= 0) {
            result = sent;
        } else {
            error = errno;
        }
    }
    if (result < 0) {
        errno = error;
    }
    return result;
}
