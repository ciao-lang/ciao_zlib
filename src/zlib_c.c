/*
 *  zlib_c.c
 *
 *  Raw deflate of a file into a C buffer, written later into a Prolog
 *  stream (see zlib.pl).
 *
 *  Copyright (C) 2026 The Ciao Development Team
 */

#include <ciao/eng.h>
#include <ciao/stream_basic.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

/* The data handed from zlib_deflate_file/7 to zlib_write_buf/2 (its
   address is the Prolog handle) */
typedef struct {
  unsigned char *data;
  size_t len;
} zbuf_t;

/* Read all of f into a malloc'ed block (NULL on error) */
static unsigned char *read_all(FILE *f, size_t *len) {
  size_t cap = 65536, n = 0, r;
  unsigned char *p = malloc(cap), *q;
  if (p == NULL) return NULL;
  while ((r = fread(p + n, 1, cap - n, f)) > 0) {
    n += r;
    if (n == cap) {
      cap *= 2;
      if ((q = realloc(p, cap)) == NULL) { free(p); return NULL; }
      p = q;
    }
  }
  if (ferror(f)) { free(p); return NULL; }
  *len = n;
  return p;
}

/* Raw deflate of in[0..ulen) into a malloc'ed block (NULL on error) */
static unsigned char *deflate_raw(const unsigned char *in, size_t ulen, int level, size_t *clen) {
  z_stream z;
  memset(&z, 0, sizeof(z));
  if (deflateInit2(&z, level, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY) != Z_OK) return NULL;
  uLong bound = deflateBound(&z, ulen);
  unsigned char *out = malloc(bound);
  if (out == NULL) { deflateEnd(&z); return NULL; }
  z.next_in = (Bytef *)in;
  z.avail_in = ulen;
  z.next_out = out;
  z.avail_out = bound;
  if (deflate(&z, Z_FINISH) != Z_STREAM_END) { deflateEnd(&z); free(out); return NULL; }
  *clen = z.total_out;
  deflateEnd(&z);
  return out;
}

static zbuf_t *buf_of(tagged_t t) {
  return (zbuf_t *)(uintptr_t)TaggedToIntmach(t);
}

/* zlib_deflate_file(+Path, +Level, -Method, -Crc, -USize, -CSize, -Buf) */
CBOOL__PROTO(prolog_zlib_deflate_file) {
  ERR__FUNCTOR("zlib:zlib_deflate_file", 7);
  DEREF(X(0), X(0));
  if (!TaggedIsATM(X(0))) ERROR_IN_ARG(X(0), 1, ERR_type_error(atom));
  DEREF(X(1), X(1));
  if (!TaggedIsSmall(X(1))) ERROR_IN_ARG(X(1), 2, ERR_type_error(integer));
  intmach_t level = GetSmall(X(1)); /* (an invalid one: deflateInit2() fails) */

  FILE *f = fopen(GetString(X(0)), "rb");
  if (f == NULL) BUILTIN_ERROR(ERR_existence_error(source_sink), X(0), 1);
  size_t ulen;
  unsigned char *in = read_all(f, &ulen);
  fclose(f);
  if (in == NULL) BUILTIN_ERROR(ERR_system_error, X(0), 1);
  if (ulen >= 0xffffffffUL) { free(in); BUILTIN_ERROR(ERR_system_error, X(0), 1); }

  uLong crc = crc32(0L, in, ulen);
  size_t clen;
  unsigned char *out = deflate_raw(in, ulen, level, &clen);
  if (out == NULL) { free(in); BUILTIN_ERROR(ERR_system_error, X(0), 1); }

  zbuf_t *b = malloc(sizeof(zbuf_t));
  if (b == NULL) { free(in); free(out); BUILTIN_ERROR(ERR_system_error, X(0), 1); }
  int method;
  if (clen < ulen) {
    method = 8; b->data = out; b->len = clen; free(in);
  } else {
    method = 0; b->data = in; b->len = ulen; free(out);
  }

  CBOOL__UNIFY(MakeSmall(method), X(2));
  CBOOL__UNIFY(IntmachToTagged((intmach_t)crc), X(3));
  CBOOL__UNIFY(IntmachToTagged((intmach_t)ulen), X(4));
  CBOOL__UNIFY(IntmachToTagged((intmach_t)b->len), X(5));
  CBOOL__LASTUNIFY(IntmachToTagged((intmach_t)(uintptr_t)b), X(6));
}

/* zlib_write_buf(+Buf, +Stream) */
CBOOL__PROTO(prolog_zlib_write_buf) {
  ERR__FUNCTOR("zlib:zlib_write_buf", 2);
  int errcode;
  DEREF(X(0), X(0));
  if (!IsInteger(X(0))) ERROR_IN_ARG(X(0), 1, ERR_type_error(integer));
  stream_node_t *s = stream_to_ptr_check(X(1), 'w', &errcode);
  if (!s) BUILTIN_ERROR(errcode, X(1), 2);
  zbuf_t *b = buf_of(X(0));
  CVOID__CALL(s->ops->putbytes, s, (const char *)b->data, b->len);
  free(b->data);
  free(b);
  CBOOL__PROCEED;
}

/* zlib_free_buf(+Buf) */
CBOOL__PROTO(prolog_zlib_free_buf) {
  ERR__FUNCTOR("zlib:zlib_free_buf", 1);
  DEREF(X(0), X(0));
  if (!IsInteger(X(0))) ERROR_IN_ARG(X(0), 1, ERR_type_error(integer));
  zbuf_t *b = buf_of(X(0));
  free(b->data);
  free(b);
  CBOOL__PROCEED;
}
