import 'dart:io';

import 'package:flutter/material.dart';

/// Native implementation: the saved avatar path is a real local file.
ImageProvider avatarPhotoProvider(String path) => FileImage(File(path));
