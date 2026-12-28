/*
 * MSMD5.c - one MD5 implementation for the whole app.
 *
 * The prebuilt OpenSSL in Vendor/libtransmission and MobileVLCKit both define
 * MD5_Init / MD5_Update / MD5_Final. OpenSSL's copies are removed from
 * libcrypto.a by scripts/fetch-torrent-libs.sh. This file supplies those
 * names (plus MD5_Transform and MD5) with the OpenSSL MD5_CTX layout, so
 * libssl, libcrypto, VLCKit's libarchive/libdsm code and the app all use one
 * implementation.
 */
#include <stddef.h>
#include <string.h>

typedef struct MD5state_st {
    unsigned int A, B, C, D;
    unsigned int Nl, Nh;
    unsigned int data[16];
    unsigned int num;
} MD5_CTX;

#define MD5_ROL(x, n) (((x) << (n)) | ((x) >> (32 - (n))))

static const unsigned int kMSMD5K[64] = {
    0xd76aa478u, 0xe8c7b756u, 0x242070dbu, 0xc1bdceeeu,
    0xf57c0fafu, 0x4787c62au, 0xa8304613u, 0xfd469501u,
    0x698098d8u, 0x8b44f7afu, 0xffff5bb1u, 0x895cd7beu,
    0x6b901122u, 0xfd987193u, 0xa679438eu, 0x49b40821u,
    0xf61e2562u, 0xc040b340u, 0x265e5a51u, 0xe9b6c7aau,
    0xd62f105du, 0x02441453u, 0xd8a1e681u, 0xe7d3fbc8u,
    0x21e1cde6u, 0xc33707d6u, 0xf4d50d87u, 0x455a14edu,
    0xa9e3e905u, 0xfcefa3f8u, 0x676f02d9u, 0x8d2a4c8au,
    0xfffa3942u, 0x8771f681u, 0x6d9d6122u, 0xfde5380cu,
    0xa4beea44u, 0x4bdecfa9u, 0xf6bb4b60u, 0xbebfbc70u,
    0x289b7ec6u, 0xeaa127fau, 0xd4ef3085u, 0x04881d05u,
    0xd9d4d039u, 0xe6db99e5u, 0x1fa27cf8u, 0xc4ac5665u,
    0xf4292244u, 0x432aff97u, 0xab9423a7u, 0xfc93a039u,
    0x655b59c3u, 0x8f0ccc92u, 0xffeff47du, 0x85845dd1u,
    0x6fa87e4fu, 0xfe2ce6e0u, 0xa3014314u, 0x4e0811a1u,
    0xf7537e82u, 0xbd3af235u, 0x2ad7d2bbu, 0xeb86d391u
};

static const unsigned char kMSMD5S[64] = {
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21
};

/* Mix one 64-byte block into the state. */
static void ms_md5_block(MD5_CTX *c, const unsigned char *p)
{
    unsigned int x[16];
    unsigned int a = c->A, b = c->B, cc = c->C, d = c->D;
    unsigned int f, g, tmp;
    int i;

    for (i = 0; i < 16; i++) {
        x[i] = (unsigned int)p[0] | ((unsigned int)p[1] << 8) |
               ((unsigned int)p[2] << 16) | ((unsigned int)p[3] << 24);
        p += 4;
    }

    for (i = 0; i < 64; i++) {
        if (i < 16) {
            f = (b & cc) | (~b & d);
            g = (unsigned int)i;
        } else if (i < 32) {
            f = (d & b) | (~d & cc);
            g = (5u * (unsigned int)i + 1u) & 15u;
        } else if (i < 48) {
            f = b ^ cc ^ d;
            g = (3u * (unsigned int)i + 5u) & 15u;
        } else {
            f = cc ^ (b | ~d);
            g = (7u * (unsigned int)i) & 15u;
        }
        tmp = d;
        d = cc;
        cc = b;
        b = b + MD5_ROL(a + f + kMSMD5K[i] + x[g], kMSMD5S[i]);
        a = tmp;
    }

    c->A += a;
    c->B += b;
    c->C += cc;
    c->D += d;
}

int MD5_Init(MD5_CTX *c)
{
    c->A = 0x67452301u;
    c->B = 0xefcdab89u;
    c->C = 0x98badcfeu;
    c->D = 0x10325476u;
    c->Nl = 0;
    c->Nh = 0;
    c->num = 0;
    return 1;
}

void MD5_Transform(MD5_CTX *c, const unsigned char *data)
{
    ms_md5_block(c, data);
}

int MD5_Update(MD5_CTX *c, const void *data, size_t len)
{
    const unsigned char *p = (const unsigned char *)data;
    unsigned char *buf = (unsigned char *)c->data;
    unsigned long bits;

    bits = (unsigned long)c->Nl + (((unsigned long)len) << 3);
    if (bits < (unsigned long)c->Nl) {
        c->Nh++;
    }
    c->Nh += (unsigned long)(len >> 29);
    c->Nl = (unsigned int)bits;

    if (c->num) {
        unsigned int need = 64u - c->num;
        if (len < (size_t)need) {
            memcpy(buf + c->num, p, len);
            c->num += (unsigned int)len;
            return 1;
        }
        memcpy(buf + c->num, p, need);
        p += need;
        len -= need;
        ms_md5_block(c, buf);
        c->num = 0;
    }

    while (len >= 64) {
        ms_md5_block(c, p);
        p += 64;
        len -= 64;
    }

    if (len) {
        memcpy(buf, p, len);
        c->num = (unsigned int)len;
    }
    return 1;
}

int MD5_Final(unsigned char *md, MD5_CTX *c)
{
    unsigned char *buf = (unsigned char *)c->data;
    unsigned int n = c->num;
    unsigned int i;

    buf[n++] = 0x80;
    if (n > 56u) {
        memset(buf + n, 0, 64u - n);
        ms_md5_block(c, buf);
        n = 0;
    }
    memset(buf + n, 0, 56u - n);

    buf[56] = (unsigned char)(c->Nl);
    buf[57] = (unsigned char)(c->Nl >> 8);
    buf[58] = (unsigned char)(c->Nl >> 16);
    buf[59] = (unsigned char)(c->Nl >> 24);
    buf[60] = (unsigned char)(c->Nh);
    buf[61] = (unsigned char)(c->Nh >> 8);
    buf[62] = (unsigned char)(c->Nh >> 16);
    buf[63] = (unsigned char)(c->Nh >> 24);
    ms_md5_block(c, buf);

    for (i = 0; i < 4; i++) {
        unsigned int v = (i == 0) ? c->A : (i == 1) ? c->B : (i == 2) ? c->C : c->D;
        md[i * 4 + 0] = (unsigned char)(v);
        md[i * 4 + 1] = (unsigned char)(v >> 8);
        md[i * 4 + 2] = (unsigned char)(v >> 16);
        md[i * 4 + 3] = (unsigned char)(v >> 24);
    }

    memset(c, 0, sizeof(*c));
    return 1;
}

unsigned char *MD5(const unsigned char *d, size_t n, unsigned char *md)
{
    static unsigned char fallback[16];
    MD5_CTX c;

    if (md == NULL) {
        md = fallback;
    }
    if (!MD5_Init(&c)) {
        return NULL;
    }
    MD5_Update(&c, d, n);
    MD5_Final(md, &c);
    return md;
}
