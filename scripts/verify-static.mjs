import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const appRoot = path.join(root, 'app');
const problems = [];
let checked = 0;

function check(condition, message) {
  checked++;
  if (!condition) {
    problems.push(message);
  }
}

function readText(file) {
  return fs.readFileSync(file, 'utf8');
}

function parseJson5(file) {
  const source = readText(file);
  return new Function('return (' + source + ')')();
}

function walk(dir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      if (entry.name === 'node_modules' || entry.name === 'build' || entry.name === '.hvigor') {
        continue;
      }
      walk(full, out);
    } else {
      out.push(full);
    }
  }
  return out;
}

const required = [
  'app/build-profile.json5',
  'app/AppScope/app.json5',
  'app/hvigorfile.ts',
  'app/oh-package.json5',
  'app/hvigor/hvigor-config.json5',
  'app/entry/build-profile.json5',
  'app/entry/hvigorfile.ts',
  'app/entry/oh-package.json5',
  'app/entry/src/main/module.json5',
  'app/entry/src/main/ets/entryability/EntryAbility.ets',
  'app/entry/src/main/ets/pages/Index.ets',
  'app/entry/src/main/ets/store/CampusStore.ets',
  'app/entry/src/main/ets/domain/CampusModels.ts',
  'app/entry/src/main/resources/base/profile/main_pages.json',
  'tests/campus-models.test.mjs',
  'tests/http-api.test.mjs',
  'tests/auth-security.test.mjs',
  'cangjie_core/src/main.cj',
  'cangjie_core/build/campus_core.exe',
  'cangjie_server/src/main.cj',
  'scripts/build-server.ps1'
];
for (const relative of required) {
  check(fs.existsSync(path.join(root, relative)), '缺少必需文件: ' + relative);
}

let appConfig = null;
let moduleConfig = null;
let pagesConfig = null;
try {
  appConfig = parseJson5(path.join(root, 'app/AppScope/app.json5'));
  check(typeof appConfig.app?.bundleName === 'string' && appConfig.app.bundleName.length > 0,
    'app.json5 缺少 app.bundleName');
  check(typeof appConfig.app?.label === 'string', 'app.json5 缺少 app.label');
} catch (error) {
  problems.push('app.json5 不是可解析的 JSON5: ' + error.message);
}

try {
  moduleConfig = parseJson5(path.join(root, 'app/entry/src/main/module.json5'));
  const module = moduleConfig.module;
  check(module?.type === 'entry', 'module.json5 的 module.type 应为 entry');
  check(module?.mainElement === 'EntryAbility', 'module.json5 的 mainElement 应为 EntryAbility');
  check(Array.isArray(module?.requestPermissions) &&
    module.requestPermissions.some((permission) => permission.name === 'ohos.permission.INTERNET'),
    'module.json5 缺少 ohos.permission.INTERNET');
  check(Array.isArray(module?.abilities) && module.abilities.length > 0, 'module.json5 缺少 abilities');
  if (Array.isArray(module?.abilities)) {
    for (const ability of module.abilities) {
      if (ability.srcEntry) {
        const entryPath = path.join(appRoot, 'entry/src/main', ability.srcEntry);
        check(fs.existsSync(entryPath), 'ability.srcEntry 不存在: ' + ability.srcEntry);
      }
    }
  }
  if (Array.isArray(module?.extensionAbilities)) {
    for (const ability of module.extensionAbilities) {
      if (ability.srcEntry) {
        const entryPath = path.join(appRoot, 'entry/src/main', ability.srcEntry);
        check(fs.existsSync(entryPath), 'extensionAbility.srcEntry 不存在: ' + ability.srcEntry);
      }
    }
  }
} catch (error) {
  problems.push('module.json5 不是可解析的 JSON5: ' + error.message);
}

try {
  pagesConfig = parseJson5(path.join(root, 'app/entry/src/main/resources/base/profile/main_pages.json'));
  check(Array.isArray(pagesConfig.src) && pagesConfig.src.includes('pages/Index'),
    'main_pages.json 必须注册 pages/Index');
  for (const page of (pagesConfig.src ?? [])) {
    const pageFile = path.join(appRoot, 'entry/src/main/ets', page + '.ets');
    check(fs.existsSync(pageFile), 'main_pages.json 指向的页面不存在: ' + page);
  }
} catch (error) {
  problems.push('main_pages.json 解析失败: ' + error.message);
}

const etsDir = path.join(appRoot, 'entry/src/main/ets');
if (fs.existsSync(etsDir)) {
  const etsFiles = walk(etsDir).filter((file) => file.endsWith('.ets') || file.endsWith('.ts'));
  for (const file of etsFiles) {
    const text = readText(file);
    const trimmed = text.trim();
    if (!trimmed.endsWith('}') && !trimmed.endsWith(';')) {
      problems.push('文件似乎被截断: ' + path.relative(root, file));
    }
    for (const match of text.matchAll(/from\s+['"]([^'"]+)['"]/g)) {
      const spec = match[1];
      if (!spec.startsWith('.')) {
        continue;
      }
      const base = path.resolve(path.dirname(file), spec);
      const candidates = [base, base + '.ets', base + '.ts', base + '.js', base + '.d.ts'];
      check(candidates.some((candidate) => fs.existsSync(candidate)),
        '相对导入找不到目标: ' + spec + '，来自 ' + path.relative(root, file));
    }
    if (file.endsWith('Index.ets')) {
      check(text.includes('@Entry'), 'Index.ets 缺少 @Entry');
      check(text.includes('@Component'), 'Index.ets 缺少 @Component');
      check(!text.includes('Hello World'), 'Index.ets 仍是空模板');
      check(text.includes('campusStore'), 'Index.ets 没有接入 CampusStore');
    }
  }
  check(etsFiles.length >= 4, 'ets 源文件太少，可能是模板未写完整');
}

const entryAbility = path.join(etsDir, 'entryability/EntryAbility.ets');
if (fs.existsSync(entryAbility)) {
  const text = readText(entryAbility);
  check(text.includes('campusStore.init'), 'EntryAbility 没有在加载页面前初始化存储');
  check(text.includes("loadContent('pages/Index'"), 'EntryAbility 没有加载 pages/Index');
}

const store = path.join(etsDir, 'store/CampusStore.ets');
if (fs.existsSync(store)) {
  const text = readText(store);
  check(text.includes("from '@kit.NetworkKit'"), 'CampusStore 没有使用 NetworkKit HTTP');
  check(text.includes('http.createHttp'), 'CampusStore 没有创建 HTTP 请求');
  check(text.includes('/api/auth/login') && text.includes('/api/auth/register') &&
    text.includes('/api/auth/logout') && text.includes('/api/snapshot'),
    'CampusStore 没有接入登录、注册、登出与快照接口');
  check(text.includes('/api/signup') && text.includes('/api/cancel'),
    'CampusStore 没有接入报名和取消接口');
  check(text.includes('/api/publish') && text.includes('/api/roster') && text.includes('/api/reset'),
    'CampusStore 没有接入发布、名单和重置接口');
  check(text.includes("from '@kit.AssetStoreKit'") && text.includes('asset.query') && text.includes('asset.add'),
    'CampusStore 没有通过 Asset Store Kit 保存会话令牌');
  check(text.includes('Bearer ') && text.includes('Authorization'),
    'CampusStore 没有统一使用 Bearer 身份');
  check(!text.includes('getPreferences') && !text.includes('preferences.'),
    'CampusStore 仍在直接使用本地 preferences');
  check(text.includes('/api/roster/remove') && text.includes('/api/admin/users') &&
    text.includes('/api/admin/users/role') && text.includes('/api/admin/clubs/admins'),
    'CampusStore 没有接入清退与角色管理接口');
  check(text.includes('managedClubIds') && text.includes('removedByMe') && text.includes('removeSignup'),
    'CampusStore 没有使用多社团管理范围与清退状态');
}

const models = path.join(etsDir, 'domain/CampusModels.ts');
if (fs.existsSync(models)) {
  const text = readText(models);
  check(text.includes("'club_admin'") && text.includes("'system_admin'") &&
    text.includes("'removed'") && text.includes('managedClubIds') && text.includes('removedByMe'),
    'CampusModels 缺少多角色、管理范围或清退状态定义');
}

const index = path.join(etsDir, 'pages/Index.ets');
if (fs.existsSync(index)) {
  const text = readText(index);
  check(text.includes('canUseClubAdmin') && text.includes('openAdminConsole') &&
    text.includes('requestRemove') && text.includes('adminSetRole') && text.includes('adminToggleClub'),
    'Index.ets 没有接入多角色入口、清退确认或系统管理操作');
  check(text.includes('formClubId') && text.includes('this.managedClubs'),
    'Index.ets 没有发布时可选择目标社团');
  check(text.includes('@Builder MainNav') && text.includes('@Builder MainTab') &&
    text.includes('openMainTab(tabKey') && text.includes("this.MainTab('home'") &&
    text.includes("this.MainTab('mine'") && text.includes("this.MainTab('manage'") &&
    text.includes("this.MainTab('admin'") && !text.includes('RoleNavBar') &&
    !text.includes('StudentNav'), 'Index.ets 底部角色页签未统一或仍保留旧顶部导航');
}

const serverSource = path.join(root, 'cangjie_server/src/main.cj');
if (fs.existsSync(serverSource)) {
  const text = readText(serverSource);
  check(text.includes('TcpServerSocket') && text.includes('routeRequest'),
    '仓颉服务没有 HTTP 服务器入口');
  check(text.includes('sqlite3_prepare_v2'), '仓颉服务没有直接调用 SQLite');
  check(text.includes('PRAGMA foreign_keys = ON'), '仓颉服务没有启用 SQLite 外键');
  check(text.includes('BEGIN IMMEDIATE') && text.includes('ROLLBACK') && text.includes('COMMIT'),
    '仓颉服务没有使用 SQL 事务');
  check(text.includes('uq_signup_active'), '仓颉服务缺少有效报名的部分唯一索引');
  check(text.includes('BCryptDeriveKeyPBKDF2') && text.includes('BCryptGenRandom'),
    '仓颉服务没有使用 CNG 哈希与随机数');
  check(text.includes('auth_credentials') && text.includes('auth_sessions') && text.includes('token_hash'),
    '仓颉服务没有账号凭据与会话表');
  check(text.includes('bearerTokenFromRequest') && text.includes('authenticateToken'),
    '仓颉服务没有统一 Bearer 认证入口');
  check(!text.includes('func login(userId'),
    '仓颉服务仍保留无密码的旧 userId 登录方法');
  check(text.includes('club_admins') && text.includes('roleRank') && text.includes('canManageClub'),
    '仓颉服务没有多社团管理员与等级角色授权');
  check(text.includes('migrateToV3') && text.includes('PRAGMA user_version = 3') &&
    text.includes("state IN ('active','cancelled','removed')"),
    '仓颉服务没有 v3 角色/清退状态迁移');
  check(text.includes('/api/roster/remove') && text.includes('/api/admin/users/role') &&
    text.includes('/api/admin/clubs/admins') && text.includes('/api/admin/users'),
    '仓颉服务没有暴露清退与角色管理接口');
  check(text.includes('func createClub(') && text.includes('func isValidHexColor(') &&
    text.includes('club_created') && text.includes('"/api/admin/clubs"'),
    '仓颉服务没有系统管理员创建社团接口或主题色校验');
  check(text.includes('func dissolveClub(') && text.includes('club_dissolved') &&
    text.includes('/api/admin/clubs/dissolve') && text.includes('DELETE FROM signups'),
    '仓颉服务没有系统管理员解散社团接口或级联清理');
  check(text.includes('func signupHistoryJson(') && text.includes('/api/signup-history') &&
    text.includes('signupHistoryJson(auth.userId') &&
    text.includes('SELECT club_id FROM club_admins WHERE user_id ='),
    '仓颉服务没有管理员历史报名查询接口或社团范围过滤');
}

if (problems.length === 0) {
  console.log('STATIC CHECK PASSED: ' + checked + ' checks');
  console.log('App structure, resource pointers, local imports and source markers look consistent.');
} else {
  console.error('STATIC CHECK FAILED: ' + problems.length + ' problem(s)');
  for (const problem of problems) {
    console.error('- ' + problem);
  }
  process.exitCode = 1;
}
