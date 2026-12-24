const fs = require('fs');
const path = require('path');
const yauzl = require('yauzl');

const DEFAULTS = {
  maxEntries: 5000, // a big TV Time or Letterboxd export has a few dozen files, a big Trakt one a few hundred
  maxEntryBytes: 60 * 1024 * 1024, // per file, uncompressed: each is read into memory
  maxTotalBytes: 150 * 1024 * 1024, // all files together, uncompressed
};

function isSymlink(entry) {
  // Unix mode lives in the top 16 bits of the external attributes; 0o120000 = symbolic link.
  return ((entry.externalFileAttributes >>> 16) & 0o170000) === 0o120000;
}

function fail(message) {
  const err = new Error(message);
  err.status = 400;
  return err;
}

/**
 * Reads the files `isWanted(path)` says yes to from a zip straight into `outDir` (which must be empty),
 * under names we choose. Never extracts anything else, never follows or creates links, and stops at
 * size and entry-count caps, so a crafted zip can't write outside `outDir` or exhaust memory or disk.
 * Resolves with [{ name: its path in the zip, file: where it is now }].
 */
function readImportZip(zipPath, outDir, isWanted, options = {}) {
  const limits = { ...DEFAULTS, ...options };
  return new Promise((resolve, reject) => {
    // yauzl refuses absolute paths and ".." in names, and checks each entry's real size against its header.
    yauzl.open(zipPath, { lazyEntries: true, validateEntrySizes: true, strictFileNames: true }, (openErr, zip) => {
      if (openErr) return reject(fail('That file is not a readable zip.'));
      if (zip.entryCount > limits.maxEntries) {
        zip.close();
        return reject(fail('That zip has too many files to be a watch history.'));
      }

      const written = [];
      let total = 0;
      let settled = false;
      let active = null; // { stream, out, file } while an entry is being written
      const done = (err) => {
        if (settled) return;
        settled = true;
        if (active) {
          active.stream.destroy();
          active.out.destroy();
          fs.rm(active.file, { force: true }, () => {});
        }
        zip.close();
        if (err) reject(err.status ? err : fail(`Could not read that zip: ${err.message}`));
        else resolve(written);
      };

      zip.on('error', done);
      zip.on('end', () => done(null));
      zip.on('entry', (entry) => {
        if (!isWanted(entry.fileName)) return zip.readEntry();
        const name = path.posix.basename(entry.fileName);
        if (isSymlink(entry)) return done(fail('That zip contains a link where a file should be.'));
        if (entry.uncompressedSize > limits.maxEntryBytes) return done(fail(`${name} is too large.`));

        zip.openReadStream(entry, (streamErr, stream) => {
          if (streamErr) return done(streamErr);
          // 'wx': create only, never overwrite or follow an existing file.
          const file = path.join(outDir, String(written.length));
          const out = fs.createWriteStream(file, { flags: 'wx' });
          active = { stream, out, file };
          let bytes = 0;
          stream.on('data', (chunk) => {
            bytes += chunk.length;
            total += chunk.length;
            if (bytes > limits.maxEntryBytes || total > limits.maxTotalBytes) {
              done(fail(`${name} is too large.`));
            }
          });
          stream.on('error', done);
          out.on('error', done);
          out.on('finish', () => {
            active = null;
            written.push({ name: entry.fileName, file });
            zip.readEntry();
          });
          stream.pipe(out);
        });
      });
      zip.readEntry();
    });
  });
}

module.exports = { readImportZip };
