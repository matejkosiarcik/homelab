import mime from 'mime-types';

const extensions = new Set(Object.values(mime.extensions).flat());
const types = new Map();
const charsetTypes = new Set();

for (const extension of [...extensions].sort()) {
    const type = mime.lookup(extension);
    if (!type) {
        continue;
    }

    if (!types.has(type)) {
        types.set(type, []);
    }
    types.get(type).push(extension);

    if (type !== 'text/html' && mime.contentType(extension)?.includes('charset=utf-8')) {
        charsetTypes.add(type);
    }
}

console.log('types {');
for (const [type, typeExtensions] of types) {
    console.log(`    ${type} ${typeExtensions.join(' ')};`);
}
console.log('}');
console.log(`charset_types ${[...charsetTypes].join(' ')};`);
