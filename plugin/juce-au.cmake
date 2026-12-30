# Een Audio Unit kan aan haar DAW vragen of er opgenomen wordt (transportStateProc2). JUCE 8.0.6 vraagt enkel of er gespeeld wordt.
# Dit voegt die vraag toe, vlak voor JUCE het antwoord aan de plugin geeft. Vindt het de plaats niet, dan stopt de bouw.
set(AU "${JUCE_SOURCE_DIR}/modules/juce_audio_plugin_client/juce_audio_plugin_client_AU_1.mm")
file(READ "${AU}" T)
string(FIND "${T}" "transportStateProc2" AL)
if(AL EQUAL -1)
  set(PLEK "            info.setHostTimeNs ((audioUnit.lastTimeStamp.mFlags")
  string(FIND "${T}" "${PLEK}" EERSTE)
  string(FIND "${T}" "${PLEK}" LAATSTE REVERSE)
  if(EERSTE EQUAL -1 OR NOT EERSTE EQUAL LAATSTE)
    message(FATAL_ERROR "JUCE is veranderd: kijk juce-au.cmake na")
  endif()
  string(REPLACE "${PLEK}" "            if (const auto& daw = audioUnit.GetHostCallbackInfo(); daw.transportStateProc2 != nullptr)
            {
                Boolean speelt = false, neemtOp = false, veranderd = false, lus = false;
                Float64 plaats = 0, lusBegin = 0, lusEind = 0;

                if (daw.transportStateProc2 (daw.hostUserData, &speelt, &neemtOp, &veranderd, &plaats, &lus, &lusBegin, &lusEind) == noErr)
                    info.setIsRecording (neemtOp);
            }

${PLEK}" T "${T}")
  file(WRITE "${AU}" "${T}")
  message(STATUS "JUCE: Audio Units vragen nu ook of er opgenomen wordt")
endif()
