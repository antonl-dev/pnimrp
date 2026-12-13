# config.nims
#
# User-facing compile flags (-d:<flag>):
#   (default)      Full build (libmpv, statuscache, SSL, online search, volumeFade)
#   -d:vlc         Use libvlc backend instead of libmpv
#   -d:embedAssets Bake assets/ into a single standalone binary
#   -d:simple      Minimal build (useJsmn, no SSL/statuscache/metadata/online search)
#   -d:noEmoji     Force ASCII UI indicators instead of emojis
#   -d:dev         Debug build (disables automatic -d:release)

when defined(simple):
  switch("define", "useJsmn")

else:
  switch("define", "statuscache") #if statuscache is buggy for you remove it
  switch("define", "asynclinkadv")
  switch("define", "ssl")
  switch("define", "volumeFade")
  switch("define", "asynccheckspinner")
  #switch("define", "asynclinktimeout")

#when defined(asynclinkadv):
#  switch("define", "ssl")

when defined(nlvm):
  switch("passL", "-lmpv")
  switch("hint", "User:off")
  switch("hint", "Link:off")

when not defined(dev):
  switch("define", "release")

switch("warning", "UnusedImport:off")
switch("hint", "XDeclaredButNotUsed:off")
switch("hint", "Conf:off")
