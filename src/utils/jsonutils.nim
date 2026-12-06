# SPDX-License-Identifier: MPL-2.0
import
    os, strutils,

    utilstypes,
    assetsfs

when defined(useJsmn):
    import ../json/jsmn

proc loadCategories*(baseDir = resolveAssetsDir()): tuple[names, paths: seq[string]] =
    return listAssetCategories(baseDir)


when defined(useJsmn):
    from privjsonjsmn import loadStationJSMN, loadQuotesJSMN
else:
    from privjsonstdlib import loadStationStdLib, loadQuotesStdLib


proc loadStations*(filePath: string): tuple[names, urls: seq[string], streams: seq[seq[StreamInfo]]] =
    try:
        when defined(useJsmn):
            return loadStationJSMN(filePath)
        else:
            return loadStationStdLib(filePath)
    except IOError:
        raise newException(FileNotFoundError, "Failed to load JSON file: " & filePath)

    except Exception as e:
        when defined(useJsmn):
            if e of JsmnException:
                raise newException(JSONParseError,
                        "Failed to parse JSON file with JSMN: " &
                        getCurrentExceptionMsg())
            else: discard
        else:
            raise newException(JSONParseError, "Failed to parse JSON file: " & filePath)

proc loadQuotes*(filePath: string): QuoteData =
    try:
        when defined(useJsmn):
            return loadQuotesJSMN(filePath)
        else:
            return loadQuotesStdLib(filePath)

    except IOError:
        raise newException(FileNotFoundError, "Failed to load quotes: " & filePath)
    except Exception as e:
        when defined(useJsmn):
            if e of JsmnException:
                raise newException(JSONParseError,
                        "Failed to parse JSON file with JSMN: " &
                        getCurrentExceptionMsg())
            else: discard
        else:
            raise newException(JSONParseError, "Failed to parse JSON file: " & filePath)
