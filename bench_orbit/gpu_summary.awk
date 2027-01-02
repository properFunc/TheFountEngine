BEGIN { FS = "," }
NR == 1 { next }
NF != 5 || $1 !~ /^(Pose2|Pose2Expanded|Rigid2|Affine2)$/ { invalid = 1; exit 1 }
{
    name = $1
    total = $4 + $5
    samples[name]++
    pack[name] += $5
    combined[name] += total
    if ($5 > peak[name]) peak[name] = $5
    if (total > worst[name]) worst[name] = total
}
END {
    if (invalid || samples["Pose2"] != 40 || samples["Pose2Expanded"] != 40 ||
        samples["Rigid2"] != 40 || samples["Affine2"] != 40) exit 1
    for (name in samples) {
        print name, pack[name]/samples[name]/1e6, peak[name]/1e6, combined[name]/samples[name]/1e6, worst[name]/1e6
    }
}
