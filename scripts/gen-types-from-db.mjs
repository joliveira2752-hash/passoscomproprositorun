#!/usr/bin/env node
// -----------------------------------------------------------------------------
// Gera src/types/database.types.ts no MESMO formato do `supabase gen types`,
// lendo o schema "public" de um PostgreSQL acessível via psql.
//
// Use quando o Supabase CLI/Docker não estiver disponível. Com o CLI, prefira:
//   npm run gen:types
//
// Uso: node scripts/gen-types-from-db.mjs "<argumentos do psql>" > arquivo.ts
// (o scripts/test-db-local.sh chama este script com GEN_TYPES=1)
// -----------------------------------------------------------------------------
import { execFileSync } from 'node:child_process'

const psqlArgs = process.argv.slice(2)

const query = String.raw`
with cols as (
  select c.relname as tbl, a.attname as col, a.attnum,
         format_type(a.atttypid, a.atttypmod) as type,
         t.typcategory as cat,
         not a.attnotnull as nullable,
         a.atthasdef as has_default,
         a.attgenerated <> '' as generated,
         a.attidentity <> '' as identity
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
  join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
  join pg_type t on t.oid = a.atttypid
  where c.relkind in ('r', 'p')
),
fks as (
  select con.conname as name, src.relname as tbl,
         array(select att.attname from unnest(con.conkey) k join pg_attribute att on att.attrelid = con.conrelid and att.attnum = k) as cols,
         dst.relname as ref_tbl,
         array(select att.attname from unnest(con.confkey) k join pg_attribute att on att.attrelid = con.confrelid and att.attnum = k) as ref_cols,
         (select count(*) = 1 from pg_constraint u
            where u.conrelid = con.conrelid and u.contype in ('p','u') and u.conkey::int[] @> con.conkey::int[] and u.conkey::int[] <@ con.conkey::int[]) as one_to_one,
         dn.nspname as ref_schema
  from pg_constraint con
  join pg_class src on src.oid = con.conrelid
  join pg_namespace sn on sn.oid = src.relnamespace and sn.nspname = 'public'
  join pg_class dst on dst.oid = con.confrelid
  join pg_namespace dn on dn.oid = dst.relnamespace
  where con.contype = 'f'
),
fns as (
  select p.proname as name,
         coalesce((select array_agg(n order by o) from (
                     select a.n, a.o from unnest(coalesce(p.proargnames, '{}')) with ordinality a(n, o)
                     where coalesce((p.proargmodes)[a.o], 'i') in ('i', 'b', 'v')) q), '{}') as arg_names,
         array(select format_type(x, null) from unnest(p.proargtypes::oid[]) x) as arg_types,
         coalesce((select json_agg(json_build_object('name', a.n, 'type', format_type((p.proallargtypes)[a.o], null)) order by a.o)
                   from unnest(p.proargnames) with ordinality a(n, o)
                   where (p.proargmodes)[a.o] in ('t', 'o')), '[]') as out_cols,
         p.pronargdefaults as n_defaults,
         p.proretset as returns_set,
         format_type(p.prorettype, null) as return_type,
         rt.typrelid <> 0 as returns_row,
         (select relname from pg_class where oid = rt.typrelid) as return_rel
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
  join pg_type rt on rt.oid = p.prorettype
  where p.prokind = 'f'
    and format_type(p.prorettype, null) <> 'trigger'
    and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))
)
select json_build_object(
  'columns', (select json_agg(cols order by tbl, attnum) from cols),
  'fks', (select coalesce(json_agg(fks order by tbl, name), '[]') from fks),
  'functions', (select coalesce(json_agg(fns order by name), '[]') from fns)
)`

const raw = execFileSync('psql', [...psqlArgs, '-X', '-At', '-c', query], { encoding: 'utf8' })
const data = JSON.parse(raw.trim())

function tsType(pgType) {
  const isArray = pgType.endsWith('[]')
  const base = isArray ? pgType.slice(0, -2) : pgType
  let t
  if (/^(integer|smallint|bigint|numeric|real|double precision)/.test(base)) t = 'number'
  else if (base === 'boolean') t = 'boolean'
  else if (base === 'jsonb' || base === 'json') t = 'Json'
  else if (base === 'void') t = 'undefined'
  else t = 'string'
  return isArray ? `${t}[]` : t
}

const tables = {}
for (const c of data.columns) (tables[c.tbl] ??= []).push(c)
const fksByTable = {}
for (const f of data.fks) (fksByTable[f.tbl] ??= []).push(f)

const ind = (n) => '  '.repeat(n)
let out = ''
out += `// Gerado automaticamente a partir do schema do banco. NÃO edite à mão.\n`
out += `// Regenerar: npm run gen:types (Supabase CLI) ou GEN_TYPES=1 npm run db:test\n\n`
out += `export type Json =\n  | string\n  | number\n  | boolean\n  | null\n  | { [key: string]: Json | undefined }\n  | Json[]\n\n`
out += `export type Database = {\n${ind(1)}public: {\n${ind(2)}Tables: {\n`

for (const tbl of Object.keys(tables).sort()) {
  const cols = tables[tbl]
  out += `${ind(3)}${tbl}: {\n`
  out += `${ind(4)}Row: {\n`
  for (const c of cols) out += `${ind(5)}${c.col}: ${tsType(c.type)}${c.nullable ? ' | null' : ''}\n`
  out += `${ind(4)}}\n${ind(4)}Insert: {\n`
  for (const c of cols) {
    if (c.generated) { out += `${ind(5)}${c.col}?: never\n`; continue }
    const optional = c.nullable || c.has_default || c.identity
    out += `${ind(5)}${c.col}${optional ? '?' : ''}: ${tsType(c.type)}${c.nullable ? ' | null' : ''}\n`
  }
  out += `${ind(4)}}\n${ind(4)}Update: {\n`
  for (const c of cols) {
    if (c.generated) { out += `${ind(5)}${c.col}?: never\n`; continue }
    out += `${ind(5)}${c.col}?: ${tsType(c.type)}${c.nullable ? ' | null' : ''}\n`
  }
  out += `${ind(4)}}\n${ind(4)}Relationships: [\n`
  for (const f of (fksByTable[tbl] ?? []).filter((f) => f.ref_schema === 'public')) {
    out += `${ind(5)}{\n`
    out += `${ind(6)}foreignKeyName: "${f.name}"\n`
    out += `${ind(6)}columns: [${f.cols.map((x) => `"${x}"`).join(', ')}]\n`
    out += `${ind(6)}isOneToOne: ${f.one_to_one}\n`
    out += `${ind(6)}referencedRelation: "${f.ref_tbl}"\n`
    out += `${ind(6)}referencedColumns: [${f.ref_cols.map((x) => `"${x}"`).join(', ')}]\n`
    out += `${ind(5)}},\n`
  }
  out += `${ind(4)}]\n${ind(3)}}\n`
}
out += `${ind(2)}}\n${ind(2)}Views: {\n${ind(3)}[_ in never]: never\n${ind(2)}}\n${ind(2)}Functions: {\n`

const fnGroups = {}
for (const f of data.functions) (fnGroups[f.name] ??= []).push(f)
for (const name of Object.keys(fnGroups).sort()) {
  const variants = fnGroups[name].map((f) => {
    const nArgs = f.arg_types.length
    const args = f.arg_types.map((t, i) => {
      const argName = f.arg_names[i] || `arg${i}`
      const optional = i >= nArgs - f.n_defaults
      return `${argName}${optional ? '?' : ''}: ${tsType(t)}`
    })
    const argsTs = args.length ? `{ ${args.join('; ')} }` : 'never'
    let ret
    if (f.out_cols.length) {
      const row = `{ ${f.out_cols.map((c) => `${c.name}: ${tsType(c.type)} | null`).join('; ')} }`
      ret = f.returns_set ? `${row}[]` : row
    } else if (f.returns_row && f.return_rel) ret = `Database["public"]["Tables"]["${f.return_rel}"]["Row"]${f.returns_set ? '[]' : ''}`
    else ret = `${tsType(f.return_type)}${f.returns_set ? '[]' : ''}`
    return `{ Args: ${argsTs}; Returns: ${ret} }`
  })
  out += `${ind(3)}${name}: ${variants.join(' | ')}\n`
}
out += `${ind(2)}}\n${ind(2)}Enums: {\n${ind(3)}[_ in never]: never\n${ind(2)}}\n`
out += `${ind(2)}CompositeTypes: {\n${ind(3)}[_ in never]: never\n${ind(2)}}\n${ind(1)}}\n}\n\n`

out += `type PublicSchema = Database["public"]\n\n`
out += `export type Tables<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Row"]\n`
out += `export type TablesInsert<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Insert"]\n`
out += `export type TablesUpdate<T extends keyof PublicSchema["Tables"]> = PublicSchema["Tables"][T]["Update"]\n`
out += `export type Functions<T extends keyof PublicSchema["Functions"]> = PublicSchema["Functions"][T]\n`

process.stdout.write(out)
