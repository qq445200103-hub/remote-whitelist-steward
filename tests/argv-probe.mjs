// A real native process reports received arguments without accessing Tailscale.
const args=process.argv.slice(2);
if(args[0]==='--probe-fail'){
  console.error('ARGV_PROBE_EXPECTED_FAILURE');
  process.exit(23);
}
process.stdout.write(JSON.stringify({received:args,count:args.length}));
