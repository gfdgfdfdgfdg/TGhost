import { pbkdf2Sync, randomBytes } from 'node:crypto';
const password = process.argv[2];
if (!password || password.length < 12) throw new Error('Provide a password of at least 12 characters');
const iterations = 100000;
const salt = randomBytes(16);
const hash = pbkdf2Sync(password, salt, iterations, 32, 'sha256');
const b64 = b => b.toString('base64url');
console.log(`pbkdf2$sha256$${iterations}$${b64(salt)}$${b64(hash)}`);


