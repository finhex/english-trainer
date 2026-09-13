"""
Which file of a split dictionary a word is in.

The Cambridge and diki data are written as BUCKETS small files, one per value
of a hash of the word (FNV-1a, 32 bits, over its UTF-8 bytes), named "00" to
"ff". Split by first letter, a file was up to 7.5 MB ("s" in diki) and a word
page waited a second for it; a bucket is a few hundred KB and loads at once.

app/lib/dictionary_shards.dart computes the same name - change both together.
"""
BUCKETS = 256


def shard(word):
    h = 0x811C9DC5
    for b in word.encode("utf-8"):
        h ^= b
        h = (h * 0x01000193) & 0xFFFFFFFF
    return f"{h % BUCKETS:02x}"
