from __future__ import annotations

import hashlib
import json
import os
import re
import stat
import unicodedata
import uuid
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

import yaml
from PySide6.QtCore import QSaveFile


COLUMNS: tuple[tuple[str, str], ...] = (
    ("entrada", "Entrada"),
    ("avaliando", "Avaliando"),
    ("planejada", "Planejada"),
    ("em-andamento", "Em andamento"),
    ("arquivada", "Arquivada"),
)
COLUMN_KEYS = {key for key, _ in COLUMNS}
# Único lugar onde os tipos de registro do cofre são declarados. As ideias vivem
# nas colunas; os demais tipos, cada um em sua pasta plana.
ENTITY_FOLDERS = ("empresas", "projetos", "tarefas", "diretorias", "documentos", "decisoes")
FOLDERS = tuple(key for key, _ in COLUMNS) + ENTITY_FOLDERS
KNOWN_FIELDS = ("id", "titulo", "criada_em", "atualizada_em")
FORMAT_FILE = ".formato"
COMPANY_STATES: tuple[tuple[str, str], ...] = (
    ("ideia", "Ideia"),
    ("validacao", "Validação"),
    ("planejamento", "Planejamento"),
    ("operacao", "Operação"),
    ("pausada", "Pausada"),
    ("encerrada", "Encerrada"),
)
PROJECT_STATES: tuple[tuple[str, str], ...] = (
    ("planejamento", "Planejamento"),
    ("em-andamento", "Em andamento"),
    ("pausado", "Pausado"),
    ("concluido", "Concluído"),
    ("cancelado", "Cancelado"),
)
PROJECT_BODY = """## Objetivo


## Escopo


## Fora do escopo


## Critérios de aceite


## Decisões

"""
TASK_STATES: tuple[tuple[str, str], ...] = (
    ("a-fazer", "A fazer"),
    ("em-andamento", "Em andamento"),
    ("em-revisao", "Em revisão"),
    ("concluida", "Concluída"),
)
TASK_BODY = """## Descrição


## Critérios de aceite

"""
DECISION_STATES: tuple[tuple[str, str], ...] = (
    ("pendente", "Pendente"),
    ("aprovada", "Aprovada"),
    ("rejeitada", "Rejeitada"),
)
ENTRY_BODIES = {
    "diretorias": "## Missão\n\n\n## Responsabilidades\n\n\n## Limites\n\n",
    "decisoes": "## Contexto\n\n\n## Decisão\n\n\n## Consequências\n\n",
    "documentos": "",
}
COMPANY_BODY = """## O que é


## Problema que resolve


## Público


## Modelo de negócio


## Objetivos

"""
FORMAT_VERSION = 2
MAX_FILE_SIZE = 2 * 1024 * 1024
MAX_FILENAME_BYTES = 240
FRONT_MATTER = re.compile(r"\A---\n(.*?)\n---\n?(.*)\Z", re.DOTALL)
SECTION = re.compile(r"(?ms)^##\s+Resumo\s*$\n?(.*?)(?=^#{1,6}\s+|\Z)")
INVALID_FILENAME = re.compile(r'[<>:"/\\|?*]|[\x00-\x1f]')
WINDOWS_RESERVED = {
    "con", "prn", "aux", "nul",
    *(f"com{number}" for number in range(1, 10)),
    *(f"lpt{number}" for number in range(1, 10)),
}
INITIAL_BODY = """## Resumo


## Problema


## Público


## Possível solução


## Próximos passos

- [ ]
"""


class StorageError(RuntimeError):
    pass


class ExternalChangeError(StorageError):
    pass


class InvalidIdeaError(StorageError):
    """Conteúdo de um único arquivo inválido; o restante do cofre segue utilizável."""


class CollisionError(StorageError):
    pass


def enforce_private_tree(root: Path) -> None:
    if root.is_symlink() or not root.is_dir():
        raise StorageError("O cofre não é uma pasta privada válida.")
    pending = [root]
    directories: list[Path] = []
    files: list[tuple[Path, int]] = []
    while pending:
        directory = pending.pop()
        directories.append(directory)
        try:
            entries = list(os.scandir(directory))
        except OSError as exc:
            raise StorageError("Não foi possível verificar as permissões do cofre.") from exc
        for entry in entries:
            path = Path(entry.path)
            try:
                mode = entry.stat(follow_symlinks=False).st_mode
            except OSError as exc:
                raise StorageError("Não foi possível verificar as permissões do cofre.") from exc
            if stat.S_ISLNK(mode):
                raise StorageError("O cofre contém link simbólico inseguro.")
            if stat.S_ISDIR(mode):
                pending.append(path)
            elif stat.S_ISREG(mode):
                files.append((path, mode))
            else:
                raise StorageError("O cofre contém arquivo especial inseguro.")
    try:
        for directory in directories:
            directory.chmod(0o700)
        objects_root = root / ".git" / "objects"
        for path, mode in files:
            in_objects = objects_root in path.parents
            private_mode = 0o400 if in_objects and not (mode & stat.S_IWUSR) else 0o600
            path.chmod(private_mode)
    except OSError as exc:
        raise StorageError("Não foi possível aplicar permissões privadas ao cofre.") from exc


@dataclass(frozen=True)
class Idea:
    idea_id: str
    title: str
    body: str
    status: str
    created_at: str
    updated_at: str
    content_hash: str
    path: Path
    extra: dict = field(default_factory=dict)

    @property
    def summary(self) -> str:
        match = SECTION.search(self.body)
        value = match.group(1).strip() if match else self.body.strip()
        # No cartão, checklist vira quadradinho e os sinais de formatação somem.
        value = re.sub(r"(?m)^[ \t]*[-*+][ \t]+\[[xX]\]", "☑", value)
        value = re.sub(r"(?m)^[ \t]*[-*+][ \t]+\[ \]", "☐", value)
        value = re.sub(r"(?m)^#{1,6}[ \t]+|\*\*|`", "", value)
        return " ".join(value.split())[:240]

    @property
    def progress(self) -> str:
        """Checklist feito/total; itens em branco do modelo não contam."""
        marks = re.findall(r"(?m)^[ \t]*[-*+][ \t]+\[([ xX])\][ \t]+\S", self.body)
        return f"{sum(mark != ' ' for mark in marks)}/{len(marks)}" if marks else ""

    def as_dict(self) -> dict[str, object]:
        blockers = self.extra.get("bloqueada_por")
        return {
            "id": self.idea_id,
            "titulo": self.title,
            "resumo": self.summary,
            "corpo": self.body,
            "status": self.status,
            "criada_em": self.created_at,
            "atualizada_em": self.updated_at,
            "hash": self.content_hash,
            "arquivo": self.path.name,
            "progresso": self.progress,
            "empresa": str(self.extra.get("empresa") or ""),
            "cor": str(self.extra.get("cor") or ""),
            "estado": str(self.extra.get("estado") or ""),
            "ideia_origem": str(self.extra.get("ideia_origem") or ""),
            "responsavel": str(self.extra.get("responsavel") or ""),
            "diretoria": str(self.extra.get("diretoria") or ""),
            "prazo": str(self.extra.get("prazo") or ""),
            "instrucoes_ia": str(self.extra.get("instrucoes_ia") or ""),
            "prioridade": str(self.extra.get("prioridade") or ""),
            "projeto": str(self.extra.get("projeto") or ""),
            "bloqueada_por": [str(item) for item in blockers] if isinstance(blockers, list) else [],
        }


@dataclass(frozen=True)
class MigrationItem:
    source: Path
    destination: Path
    idea_id: str
    content_hash: str
    modified_ns: int


def title_filename(title: str) -> str:
    normalized = unicodedata.normalize("NFC", title)
    replaced = INVALID_FILENAME.sub("-", normalized).rstrip(" .")
    if replaced in {"", ".", ".."}:
        raise StorageError("O título não produz um nome de arquivo válido.")
    device_name = replaced.split(".", 1)[0].casefold()
    if device_name in WINDOWS_RESERVED:
        raise StorageError("O título corresponde a um nome reservado do Windows.")
    filename = f"{replaced}.md"
    if len(filename.encode("utf-8")) > MAX_FILENAME_BYTES:
        raise StorageError(
            f"O nome do arquivo excede o limite seguro de {MAX_FILENAME_BYTES} bytes."
        )
    return filename


def filename_key(filename: str) -> str:
    return unicodedata.normalize("NFC", filename).casefold()


def namespace(folder: str) -> str:
    """Nomes de arquivo são únicos entre todas as colunas e, nos demais tipos, por pasta."""
    return "ideia" if folder in COLUMN_KEYS else folder


def record_filename(folder: str, title: str, record_id: str) -> str:
    name = title_filename(title)
    # Fora as empresas, títulos se repetem entre contextos diferentes.
    if folder in ENTITY_FOLDERS and folder != "empresas":
        return f"{name[:-3]}--{record_id.replace('-', '')[:6]}.md"
    return name


def extra_fields(metadata: dict) -> dict:
    return {key: value for key, value in metadata.items() if key not in KNOWN_FIELDS}


def parse_format(data: bytes) -> int:
    try:
        version = int(data.decode("ascii").strip())
    except (UnicodeDecodeError, ValueError) as exc:
        raise StorageError("A versão de formato do cofre é ilegível.") from exc
    if version > FORMAT_VERSION:
        raise StorageError(
            "O cofre foi gravado por uma versão mais nova. Atualize a Matriz."
        )
    return version


def vault_format(vault: Path) -> int:
    marker = vault / FORMAT_FILE
    if marker.is_symlink():
        raise StorageError("A versão de formato do cofre não pode ser um link simbólico.")
    return parse_format(marker.read_bytes()) if marker.exists() else 1


class MarkdownStore:
    def __init__(self, vault: Path, state_dir: Path | None = None):
        requested = Path(os.path.abspath(os.fspath(vault.expanduser())))
        for component in (requested, *requested.parents):
            if component.is_symlink():
                raise StorageError(
                    f"O caminho do cofre não pode conter links simbólicos: {component}"
                )
        self.vault = requested.resolve(strict=False)
        default_state = self.vault.parent / ".biblioteca-de-ideias-state"
        self.state_dir = (state_dir or default_state).expanduser().resolve(strict=False)
        vault_format(self.vault)
        self._prepare_vault()
        enforce_private_tree(self.vault)
        self._prepare_state()
        self._recover_interrupted_migration()
        self._assert_no_orphan_migration_files()
        self._recover_interrupted_save()
        self._ideas_by_id: dict[str, Idea] = {}
        self._refresh_index()

    def _prepare_vault(self) -> None:
        if self.vault.exists() and self.vault.is_symlink():
            raise StorageError("O cofre não pode ser um link simbólico.")
        self.vault.mkdir(parents=True, exist_ok=True)
        os.chmod(self.vault, 0o700)
        for key, _ in COLUMNS:
            column = self.vault / key
            if column.exists() and (column.is_symlink() or not column.is_dir()):
                raise StorageError(f"A coluna {key} não é uma pasta segura.")
            column.mkdir(exist_ok=True)
            os.chmod(column, 0o700)
            keep = column / ".gitkeep"
            if not keep.exists():
                keep.touch()
            os.chmod(keep, 0o600)

    def _prepare_state(self) -> None:
        self.state_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
        os.chmod(self.state_dir, 0o700)
        self.journal_path = self.state_dir / "save-journal.json"
        self.backup_path = self.state_dir / "save-backup.bin"
        self.migration_journal_path = self.state_dir / "migration-journal.json"

    @staticmethod
    def _digest(data: bytes) -> str:
        return hashlib.sha256(data).hexdigest()

    def _safe_relative_path(self, relative: str) -> Path:
        target = self.vault / relative
        try:
            target.resolve(strict=False).relative_to(self.vault)
        except ValueError as exc:
            raise StorageError("O diário contém um caminho fora do cofre.") from exc
        if target.is_symlink():
            raise StorageError("O diário aponta para um link simbólico.")
        return target

    def _recover_interrupted_save(self) -> None:
        if not self.journal_path.exists():
            return
        try:
            record = json.loads(self.journal_path.read_text(encoding="utf-8"))
            source = self._safe_relative_path(record["source"])
            target = self._safe_relative_path(record["target"])
            backup = self.backup_path.read_bytes()
            self._atomic_write(source, backup)
            if target != source and target.exists():
                target.unlink()
        except (OSError, KeyError, ValueError, json.JSONDecodeError) as exc:
            raise StorageError("Não foi possível recuperar uma gravação interrompida.") from exc
        self._clear_journal()

    def _write_journal(self, source: Path, target: Path, original: bytes) -> None:
        self.backup_path.write_bytes(original)
        os.chmod(self.backup_path, 0o600)
        record = {
            "version": 1,
            "source": source.relative_to(self.vault).as_posix(),
            "target": target.relative_to(self.vault).as_posix(),
        }
        data = json.dumps(record, ensure_ascii=False).encode("utf-8")
        self._atomic_write(self.journal_path, data)
        os.chmod(self.journal_path, 0o600)

    def _clear_journal(self) -> None:
        for path in (self.journal_path, self.backup_path):
            if path.exists():
                path.unlink()

    def _failure_hook(self, stage: str) -> None:
        """Ponto de injeção usado somente por testes de recuperação."""

    def _migration_failure_hook(self, stage: str, index: int) -> None:
        """Ponto de injeção usado somente por testes de migração."""

    def _migration_recovery_failure_hook(self, stage: str, index: int) -> None:
        """Ponto de injeção usado somente por testes de retomada."""

    @staticmethod
    def _now() -> str:
        return datetime.now().astimezone().isoformat(timespec="seconds")

    @staticmethod
    def _serialize(idea_id: str, title: str, body: str, created_at: str, updated_at: str,
                   extra: dict | None = None) -> bytes:
        metadata = {
            "id": idea_id,
            "titulo": title,
            "criada_em": created_at,
            "atualizada_em": updated_at,
            **extra_fields(extra or {}),
        }
        front = yaml.safe_dump(metadata, allow_unicode=True, sort_keys=False).rstrip()
        canonical_body = body.rstrip() + "\n"
        return f"---\n{front}\n---\n\n{canonical_body}".encode("utf-8")

    @staticmethod
    def _validate_serialized_size(data: bytes) -> None:
        if len(data) > MAX_FILE_SIZE:
            raise StorageError(
                f"A ideia excede o limite de {MAX_FILE_SIZE // (1024 * 1024)} MB."
            )

    @classmethod
    def _parse(cls, path: Path, status: str) -> Idea:
        if path.is_symlink() or not path.is_file():
            raise StorageError(f"Arquivo inseguro ignorado: {path.name}")
        data = path.read_bytes()
        if len(data) > MAX_FILE_SIZE:
            raise InvalidIdeaError(f"Arquivo muito grande: {path.name}")
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError as exc:
            raise InvalidIdeaError(f"Arquivo não está em UTF-8: {path.name}") from exc
        match = FRONT_MATTER.match(text)
        if not match:
            raise InvalidIdeaError(f"Markdown sem cabeçalho válido: {path.name}")
        try:
            meta = yaml.safe_load(match.group(1))
        except (yaml.YAMLError, ValueError) as exc:
            raise InvalidIdeaError(f"Cabeçalho YAML inválido: {path.name}") from exc
        if not isinstance(meta, dict):
            raise InvalidIdeaError(f"Cabeçalho inválido: {path.name}")
        required = ("id", "titulo", "criada_em", "atualizada_em")
        if any(not isinstance(meta.get(field), str) for field in required):
            raise InvalidIdeaError(f"Campos obrigatórios inválidos: {path.name}")
        try:
            canonical_id = str(uuid.UUID(meta["id"]))
        except ValueError as exc:
            raise InvalidIdeaError(f"UUID inválido: {path.name}") from exc
        body = match.group(2)
        if body.startswith("\n"):
            body = body[1:]
        body = body.rstrip() + "\n"
        return Idea(
            idea_id=canonical_id,
            title=meta["titulo"],
            body=body,
            status=status,
            created_at=meta["criada_em"],
            updated_at=meta["atualizada_em"],
            content_hash=cls._digest(data),
            path=path,
            extra=extra_fields(meta),
        )

    def _scan(self) -> list[Idea]:
        ideas: list[Idea] = []
        ids: dict[str, Path] = {}
        names: dict[str, Path] = {}
        self.problems: list[str] = []
        vault_format(self.vault)
        for status, _ in COLUMNS:
            column = self.vault / status
            if column.is_symlink():
                raise StorageError(f"A coluna {status} se tornou um link simbólico.")
            for path in sorted(column.glob("*.md")):
                try:
                    idea = self._parse(path, status)
                except InvalidIdeaError as exc:
                    self.problems.append(str(exc))
                    continue
                if idea.idea_id in ids:
                    raise CollisionError(
                        f"UUID duplicado em {ids[idea.idea_id].name} e {path.name}."
                    )
                key = filename_key(path.name)
                if key in names:
                    raise CollisionError(
                        f"Nomes de arquivo colidem entre {names[key].name} e {path.name}."
                    )
                ids[idea.idea_id] = path
                names[key] = path
                ideas.append(idea)
        return ideas

    def _refresh_index(self) -> list[Idea]:
        ideas = self._scan()
        self._ideas_by_id = {idea.idea_id: idea for idea in ideas}
        return ideas

    def list_ideas(self) -> list[Idea]:
        return self._refresh_index()

    def _target_path(self, status: str, title: str) -> Path:
        if status not in COLUMN_KEYS:
            raise StorageError("Coluna inválida.")
        column = self.vault / status
        if column.is_symlink():
            raise StorageError("A coluna não pode ser um link simbólico.")
        target = column / title_filename(title)
        if target.is_symlink():
            raise StorageError("O arquivo da ideia não pode ser um link simbólico.")
        try:
            target.resolve(strict=False).relative_to(self.vault)
        except ValueError as exc:
            raise StorageError("O arquivo está fora do cofre.") from exc
        return target

    def _assert_name_available(self, target: Path, excluding_id: str | None = None) -> None:
        wanted = filename_key(target.name)
        for idea in self._ideas_by_id.values():
            if idea.idea_id != excluding_id and filename_key(idea.path.name) == wanted:
                raise CollisionError(f"Já existe uma ideia chamada “{target.stem}”.")

    def create(self, title: str, body: str, extra: dict | None = None,
               status: str = "entrada") -> Idea:
        if not title.strip():
            raise StorageError("Informe um título.")
        self._refresh_index()
        target = self._target_path(status, title)
        self._assert_name_available(target)
        if target.exists():
            raise CollisionError(f"Já existe um arquivo chamado “{target.name}”.")
        idea_id = str(uuid.uuid4())
        now = self._now()
        data = self._serialize(idea_id, title, body or INITIAL_BODY, now, now, extra)
        self._validate_serialized_size(data)
        self._atomic_write(target, data)
        self._refresh_index()
        return self._ideas_by_id[idea_id]

    def save_idea(
        self,
        idea_id: str,
        title: str,
        body: str,
        status: str,
        expected_hash: str,
        extra: dict | None = None,
    ) -> Idea:
        if not title.strip():
            raise StorageError("Informe um título.")
        self._refresh_index()
        current = self._ideas_by_id.get(idea_id)
        if current is None:
            raise StorageError("Ideia não encontrada.")
        if current.content_hash != expected_hash:
            raise ExternalChangeError(
                "A ideia foi alterada por outro programa. Recarregue antes de salvar."
            )
        target = self._target_path(status, title)
        self._assert_name_available(target, excluding_id=idea_id)
        if target != current.path and target.exists() and not target.samefile(current.path):
            raise CollisionError(f"Já existe um arquivo chamado “{target.name}”.")
        data = self._serialize(
            idea_id, title, body, current.created_at, self._now(),
            current.extra if extra is None else extra,
        )
        self._validate_serialized_size(data)
        self._replace_file(current.path, target, data)
        self._refresh_index()
        return self._ideas_by_id[idea_id]

    def _replace_file(self, source: Path, target: Path, data: bytes) -> None:
        original = source.read_bytes()
        self._write_journal(source, target, original)
        try:
            self._atomic_write(target, data)
            self._failure_hook("target-written")
            if target != source:
                source.unlink()
            self._failure_hook("source-removed")
        except Exception as exc:
            self._recover_interrupted_save()
            if isinstance(exc, StorageError):
                raise
            raise StorageError("A operação falhou e o arquivo original foi restaurado.") from exc
        self._clear_journal()

    def list_records(self, folder: str) -> list[Idea]:
        """Registros de um tipo (empresas, projetos…). Arquivo inválido fica de fora."""
        if folder not in ENTITY_FOLDERS:
            raise StorageError("Tipo de registro desconhecido.")
        vault_format(self.vault)
        directory = self.vault / folder
        if directory.is_symlink():
            raise StorageError(f"A pasta {folder} se tornou um link simbólico.")
        records: dict[str, Idea] = {}
        for path in sorted(directory.glob("*.md")):
            try:
                record = self._parse(path, folder)
            except InvalidIdeaError as exc:
                self.problems.append(str(exc))
                continue
            if record.idea_id in records:
                self.problems.append(f"UUID duplicado: {path.name}")
                continue
            records[record.idea_id] = record
        return sorted(records.values(), key=lambda record: record.title.casefold())

    def _record_target(self, folder: str, title: str, record_id: str,
                       current: Path | None = None) -> Path:
        directory = self.vault / folder
        if directory.is_symlink():
            raise StorageError(f"A pasta {folder} não pode ser um link simbólico.")
        directory.mkdir(exist_ok=True, mode=0o700)
        target = directory / record_filename(folder, title, record_id)
        for path in directory.glob("*.md"):
            if path != current and filename_key(path.name) == filename_key(target.name):
                raise CollisionError(f"Já existe um registro chamado “{title}”.")
        return target

    def save_record(self, folder: str, record_id: str, title: str, body: str,
                    fields: dict, expected_hash: str = "") -> Idea:
        """Cria (record_id vazio) ou atualiza um registro, preservando campos extras."""
        if not title.strip():
            raise StorageError("Informe um nome.")
        existing = {record.idea_id: record for record in self.list_records(folder)}
        current = existing.get(record_id)
        if record_id and current is None:
            raise StorageError("Registro não encontrado.")
        if current is not None and current.content_hash != expected_hash:
            raise ExternalChangeError(
                "O registro foi alterado por outro programa. Recarregue antes de salvar."
            )
        now = self._now()
        record_id = record_id or str(uuid.uuid4())
        data = self._serialize(
            record_id, title.strip(), body, current.created_at if current else now, now,
            {**(current.extra if current else {}), **fields},
        )
        self._validate_serialized_size(data)
        target = self._record_target(
            folder, title.strip(), record_id, current.path if current else None,
        )
        if current is None:
            self._atomic_write(target, data)
        else:
            self._replace_file(current.path, target, data)
        return self._parse(target, folder)

    def find(self, record_id: str) -> Idea | None:
        """Procura uma ideia ou um registro de qualquer tipo."""
        for idea in self.list_ideas():
            if idea.idea_id == record_id:
                return idea
        for folder in ENTITY_FOLDERS:
            for record in self.list_records(folder):
                if record.idea_id == record_id:
                    return record
        return None

    def delete(self, record_id: str, expected_hash: str) -> str:
        """Apaga um arquivo e devolve o caminho relativo. O histórico Git o conserva."""
        current = self.find(record_id)
        if current is None:
            raise StorageError("Registro não encontrado.")
        if current.content_hash != expected_hash:
            raise ExternalChangeError(
                "O arquivo foi alterado por outro programa. Recarregue antes de excluir."
            )
        # A cópia vem antes: sem ela, o arquivo não é apagado.
        trash = self.state_dir / "lixeira"
        trash.mkdir(exist_ok=True, mode=0o700)
        copy = trash / f"{current.status}__{current.idea_id}.md"
        self._atomic_write(copy, current.path.read_bytes())
        os.chmod(copy, 0o600)
        current.path.unlink()
        self._refresh_index()
        return current.path.relative_to(self.vault).as_posix()

    def list_deleted(self) -> list[tuple[Idea, float]]:
        """Excluídos neste computador, do mais recente ao mais antigo."""
        found = []
        for path in (self.state_dir / "lixeira").glob("*__*.md"):
            folder = path.name.split("__", 1)[0]
            if folder not in FOLDERS:
                continue
            try:
                found.append((self._parse(path, folder), path.stat().st_mtime))
            except (OSError, StorageError):
                continue
        return sorted(found, key=lambda item: item[1], reverse=True)

    def restore(self, record_id: str) -> Idea:
        record = next((item for item, _ in self.list_deleted() if item.idea_id == record_id), None)
        if record is None:
            raise StorageError("Item excluído não encontrado.")
        if self.find(record_id) is not None:
            raise CollisionError("Já existe um arquivo com a mesma identidade.")
        for key, folder, label in (("projeto", "projetos", "o projeto"),
                                   ("empresa", "empresas", "a empresa")):
            parent = record.extra.get(key)
            # Ideias convivem com vínculo ausente; os demais ficariam invisíveis.
            if parent and record.status not in COLUMN_KEYS and not any(
                    item.idea_id == parent for item in self.list_records(folder)):
                raise StorageError(f"Restaure antes {label} a que este item pertence.")
        directory = self.vault / record.status
        if directory.is_symlink():
            raise StorageError("A pasta de destino não pode ser um link simbólico.")
        directory.mkdir(exist_ok=True, mode=0o700)
        target = directory / record_filename(record.status, record.title, record.idea_id)
        if record.status in COLUMN_KEYS:
            self._assert_name_available(target)
        if target.exists():
            raise CollisionError(f"Já existe um arquivo chamado “{target.name}”.")
        self._atomic_write(target, record.path.read_bytes())
        record.path.unlink()
        self._refresh_index()
        return self._parse(target, record.status)

    def mark_format(self) -> str:
        """Grava a versão de formato na primeira vez que o cofre usa um tipo novo."""
        if vault_format(self.vault) >= FORMAT_VERSION:
            return ""
        self._atomic_write(self.vault / FORMAT_FILE, f"{FORMAT_VERSION}\n".encode("ascii"))
        return FORMAT_FILE

    def plan_title_migration(self) -> list[MigrationItem]:
        ideas = self._refresh_index()
        destinations: dict[str, Path] = {}
        plan: list[MigrationItem] = []
        for idea in ideas:
            destination = self._target_path(idea.status, idea.title)
            key = filename_key(destination.name)
            previous = destinations.get(key)
            if previous is not None and previous != idea.path:
                raise CollisionError(
                    f"A migração produziria nomes colidentes: {previous.name} e {destination.name}."
                )
            destinations[key] = idea.path
            if idea.path != destination:
                stat = idea.path.stat()
                plan.append(
                    MigrationItem(
                        source=idea.path,
                        destination=destination,
                        idea_id=idea.idea_id,
                        content_hash=idea.content_hash,
                        modified_ns=stat.st_mtime_ns,
                    )
                )
        return plan

    def apply_title_migration(self, plan: list[MigrationItem]) -> None:
        current_plan = self.plan_title_migration()
        if [(item.source, item.destination) for item in current_plan] != [
            (item.source, item.destination) for item in plan
        ]:
            raise StorageError("O cofre mudou desde o planejamento da migração.")
        records = []
        for item in plan:
            migration_nonce = uuid.uuid4().hex
            records.append(
                {
                    "source": item.source.relative_to(self.vault).as_posix(),
                    "temporary": item.source.with_name(f".migration-{migration_nonce}.tmp").relative_to(self.vault).as_posix(),
                    "destination": item.destination.relative_to(self.vault).as_posix(),
                    "rollback": item.source.with_name(f".migration-rollback-{migration_nonce}.tmp").relative_to(self.vault).as_posix(),
                    "content_hash": item.content_hash,
                }
            )
        self._write_migration_journal("planned", records)
        try:
            self._migration_failure_hook("after-planned", -1)
            self._write_migration_journal("moving-to-temporary", records)
            for index, record in enumerate(records):
                os.replace(
                    self._safe_relative_path(record["source"]),
                    self._safe_relative_path(record["temporary"]),
                )
                self._migration_failure_hook("after-temporary", index)
            self._migration_failure_hook("after-temporary-phase", -1)
            self._write_migration_journal("moving-to-destination", records)
            for index, record in enumerate(records):
                os.replace(
                    self._safe_relative_path(record["temporary"]),
                    self._safe_relative_path(record["destination"]),
                )
                self._migration_failure_hook("after-destination", index)
        except OSError as exc:
            self._recover_interrupted_migration()
            raise StorageError("A migração falhou e foi revertida.") from exc
        self._clear_migration_journal()
        self._refresh_index()

    def _write_migration_journal(self, phase: str, records: list[dict[str, str]]) -> None:
        payload = json.dumps(
            {"version": 1, "phase": phase, "items": records},
            ensure_ascii=False,
            sort_keys=True,
        ).encode("utf-8")
        self._atomic_write(self.migration_journal_path, payload)
        os.chmod(self.migration_journal_path, 0o600)

    def _clear_migration_journal(self) -> None:
        if self.migration_journal_path.exists():
            self.migration_journal_path.unlink()

    def _recover_interrupted_migration(self) -> None:
        if not self.migration_journal_path.exists():
            return
        try:
            journal = json.loads(self.migration_journal_path.read_text(encoding="utf-8"))
            if journal.get("version") != 1 or not isinstance(journal.get("items"), list):
                raise ValueError("versão inválida")
            records = journal["items"]
            resolved: list[tuple[dict[str, str], Path]] = []
            all_candidates = {
                self._safe_relative_path(record[field])
                for record in records
                for field in ("source", "temporary", "destination", "rollback")
            }
            existing = [path for path in all_candidates if path.exists()]
            for record in records:
                matches = [
                    path for path in existing
                    if self._digest(path.read_bytes()) == record["content_hash"]
                ]
                if len(matches) != 1:
                    raise StorageError("A recuperação não encontrou uma cópia única de uma ideia.")
                resolved.append((record, matches[0]))

            self._write_migration_journal("recovering", records)
            for index, (record, current) in enumerate(resolved):
                rollback = self._safe_relative_path(record["rollback"])
                if current != rollback:
                    os.replace(current, rollback)
                self._migration_recovery_failure_hook("after-isolation", index)
            self._migration_recovery_failure_hook("after-isolation-phase", -1)
            for index, (record, _) in enumerate(resolved):
                rollback = self._safe_relative_path(record["rollback"])
                source = self._safe_relative_path(record["source"])
                os.replace(rollback, source)
                self._migration_recovery_failure_hook("after-restore", index)
            for path in all_candidates:
                if path.exists() and path.name.startswith(".migration-"):
                    path.unlink()
        except (OSError, KeyError, TypeError, ValueError, json.JSONDecodeError) as exc:
            raise StorageError("Não foi possível recuperar a migração interrompida.") from exc
        self._clear_migration_journal()

    def _assert_no_orphan_migration_files(self) -> None:
        orphans = [
            path
            for status, _ in COLUMNS
            for path in (self.vault / status).glob(".migration-*.tmp")
        ]
        if orphans:
            raise StorageError("Foram encontrados temporários órfãos de migração.")

    @staticmethod
    def _atomic_write(path: Path, data: bytes) -> None:
        save = QSaveFile(str(path))
        save.setDirectWriteFallback(False)
        if not save.open(QSaveFile.OpenModeFlag.WriteOnly):
            raise StorageError(f"Não foi possível abrir {path.name} para gravação segura.")
        if save.write(data) != len(data):
            save.cancelWriting()
            raise StorageError(f"Não foi possível gravar {path.name} por completo.")
        if not save.commit():
            raise StorageError(f"Não foi possível concluir a gravação segura de {path.name}.")
        try:
            os.chmod(path, 0o600)
        except OSError as exc:
            raise StorageError(f"Não foi possível proteger as permissões de {path.name}.") from exc


def adopt_external_changes(vault: Path, pending: list[str]) -> list[str]:
    """Prepara edições feitas direto na pasta e devolve os caminhos que podem ir ao Git.

    Arquivos inválidos ficam de fora, intactos. Um cartão válido com nome diferente
    do título é renomeado, sem alterar o conteúdo.
    """
    try:
        current_format = vault_format(vault)
    except StorageError:
        return []
    ideas: dict[str, Idea] = {}
    ids: set[str] = set()
    names: set[tuple[str, str]] = set()
    for status in FOLDERS:
        column = vault / status
        if column.is_symlink():
            return []
        for path in sorted(column.glob("*.md")):
            try:
                idea = MarkdownStore._parse(path, status)
            except StorageError:
                continue
            key = (namespace(status), filename_key(path.name))
            if idea.idea_id in ids or key in names:
                return []
            ids.add(idea.idea_id)
            names.add(key)
            ideas[f"{status}/{path.name}"] = idea

    accepted: list[str] = []
    deleted: list[str] = []
    incomplete = False
    for relative in pending:
        parts = relative.split("/")
        if len(parts) != 2 or parts[0] not in FOLDERS or not parts[1].endswith(".md"):
            continue
        path = vault / relative
        if not path.exists() and not path.is_symlink():
            deleted.append(relative)
            continue
        idea = ideas.get(relative)
        if idea is None:
            incomplete = True
            continue
        try:
            target = path.with_name(record_filename(parts[0], idea.title, idea.idea_id))
        except StorageError:
            incomplete = True
            continue
        if target != path:
            space = namespace(parts[0])
            key = (space, filename_key(target.name))
            taken = key in names and key != (space, filename_key(path.name))
            if taken or (target.exists() and not target.samefile(path)):
                incomplete = True
                continue
            os.rename(path, target)
            names.add(key)
            accepted.append(relative)
            relative = f"{parts[0]}/{target.name}"
        os.chmod(target, 0o600)
        accepted.append(relative)
    # Um arquivo ainda inválido pode ser a nova versão de um cartão removido.
    if current_format < FORMAT_VERSION and any(
        relative.split("/")[0] in ENTITY_FOLDERS for relative in accepted
    ):
        marker = vault / FORMAT_FILE
        marker.write_text(f"{FORMAT_VERSION}\n", encoding="ascii")
        marker.chmod(0o600)
        accepted.append(FORMAT_FILE)
    return accepted if incomplete else accepted + deleted
