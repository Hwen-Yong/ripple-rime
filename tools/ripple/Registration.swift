import Carbon
import Foundation

func registerRipple(_ target: URL) throws {
  let status = TISRegisterInputSource(target as CFURL)
  if status != noErr { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
}
