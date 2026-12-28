"""Repeatable text vectors made from word counts, so search lessons need no AI model."""
import re
import zlib

from langchain_core.embeddings import Embeddings

SIZE = 4096
COMMON = {"a", "an", "and", "are", "can", "do", "does", "for", "how", "i", "in", "is", "it", "my", "of", "on", "or", "the", "to", "we", "what", "when", "you", "your"}


class WordVectors(Embeddings):
    """Texts that share words get similar vectors. Real embedding models also match meaning."""

    def embed_query(self, text: str) -> list[float]:
        vector = [0.0] * SIZE
        for word in re.findall(r"\w+", text.lower()):
            if word not in COMMON:
                vector[zlib.crc32(word.removesuffix("s").encode()) % SIZE] += 1.0
        if not any(vector):
            vector[0] = 1.0
        return vector

    def embed_documents(self, texts: list[str]) -> list[list[float]]:
        return [self.embed_query(t) for t in texts]
