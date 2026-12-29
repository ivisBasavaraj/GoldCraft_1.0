const router = require('express').Router();
const fs = require('fs');
const path = require('path');
const multer = require('multer');
const { v4: uuidv4 } = require('uuid');
const Karagar = require('../models/Karagar');
const User = require('../models/User');
const { auth, requireRole } = require('../middleware/auth');

const registrationUploadDir = path.join(__dirname, '../../uploads/karagars');
fs.mkdirSync(registrationUploadDir, { recursive: true });

const registrationUpload = multer({
  storage: multer.diskStorage({
    destination: (_req, _file, cb) => cb(null, registrationUploadDir),
    filename: (_req, file, cb) => {
      const extension = path.extname(file.originalname || '').toLowerCase();
      cb(null, `karagar-${Date.now()}-${uuidv4().slice(0, 8)}${extension}`);
    },
  }),
  limits: { fileSize: 10 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    const isAvatar = file.fieldname === 'avatar';
    const allowed = isAvatar
      ? file.mimetype.startsWith('image/')
      : file.mimetype.startsWith('image/') || file.mimetype === 'application/pdf';
    cb(allowed ? null : new multer.MulterError('LIMIT_UNEXPECTED_FILE', file.fieldname), allowed);
  },
});

function removeUploadedFiles(files = {}) {
  for (const uploaded of Object.values(files).flat()) {
    fs.unlink(uploaded.path, () => {});
  }
}

async function nextEmployeeCode() {
  const karagars = await Karagar.find({ employeeCode: /^GC-\d+$/i }).select('employeeCode').lean();
  const highest = karagars.reduce((max, karagar) => {
    const number = Number(karagar.employeeCode.split('-')[1]);
    return Number.isInteger(number) ? Math.max(max, number) : max;
  }, 0);

  return `GC-${String(highest + 1).padStart(3, '0')}`;
}

// GET /karagars
router.get('/', auth, async (req, res) => {
  try {
    const filter = { isDeleted: { $ne: true } };
    if (req.query.isActive !== undefined) filter.isActive = req.query.isActive === 'true';
    if (req.query.meltingGroup) filter.meltingGroup = req.query.meltingGroup;
    if (req.query.search) filter.name = { $regex: req.query.search, $options: 'i' };

    const page = parseInt(req.query.page) || 1;
    const limit = parseInt(req.query.limit) || 100;
    const skip = (page - 1) * limit;

    const [items, total] = await Promise.all([
      Karagar.find(filter).sort({ name: 1 }).skip(skip).limit(limit),
      Karagar.countDocuments(filter),
    ]);
    res.json({ data: { items, total, page, limit } });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// GET /karagars/:id
router.get('/:id', auth, async (req, res) => {
  try {
    const k = await Karagar.findOne({ _id: req.params.id, isDeleted: { $ne: true } });
    if (!k) return res.status(404).json({ message: 'Karagar not found' });
    res.json({ data: k });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// POST /karagars
router.post('/', auth, requireRole('admin', 'manager'), registrationUpload.fields([
  { name: 'avatar', maxCount: 1 },
  { name: 'govtIdDocument', maxCount: 1 },
]), async (req, res) => {
  try {
    const { name, username, password, specialization, phone } = req.body;
    const avatar = req.files?.avatar?.[0];
    const govtIdDocument = req.files?.govtIdDocument?.[0];
    if (!name || !username || !password || !specialization || !govtIdDocument) {
      removeUploadedFiles(req.files);
      return res.status(400).json({
        message: 'name, username, password, specialization, and govtIdDocument are required',
      });
    }
    if (password.length < 6) {
      removeUploadedFiles(req.files);
      return res.status(400).json({ message: 'Password must be at least 6 characters' });
    }

    const normalizedUsername = username.trim().toLowerCase();
    const existingUser = await User.findOne({ username: normalizedUsername });
    if (existingUser) {
      removeUploadedFiles(req.files);
      return res.status(409).json({ message: 'Username already taken' });
    }

    const employeeCode = await nextEmployeeCode();
    const avatarUrl = avatar ? `/uploads/karagars/${avatar.filename}` : undefined;
    const govtIdDocumentUrl = `/uploads/karagars/${govtIdDocument.filename}`;
    const karagar = await Karagar.create({
      name: name.trim(),
      employeeCode,
      meltingGroup: 'General',
      specialization: specialization.trim(),
      phone: phone?.trim() || undefined,
      avatarUrl,
      govtIdDocumentUrl,
    });

    try {
      const user = await new User({
        name: karagar.name,
        username: normalizedUsername,
        password,
        role: 'karagar',
        employeeCode,
        avatarUrl,
        karagarId: karagar._id,
      }).save();
      res.status(201).json({ data: { ...karagar.toObject(), userId: user._id } });
    } catch (err) {
      await Karagar.findByIdAndDelete(karagar._id);
      throw err;
    }
  } catch (err) {
    removeUploadedFiles(req.files);
    res.status(400).json({ message: err.message });
  }
});

// PATCH /karagars/:id
router.patch(
  '/:id',
  auth,
  requireRole('admin', 'manager'),
  registrationUpload.fields([
    { name: 'avatar', maxCount: 1 },
    { name: 'govtIdDocument', maxCount: 1 },
  ]),
  async (req, res) => {
  try {
    const allowed = ['name', 'meltingGroup', 'specialization', 'phone', 'avatarUrl', 'isActive'];
    const update = {};
    allowed.forEach(f => { if (req.body[f] !== undefined) update[f] = req.body[f]; });
    const avatar = req.files?.avatar?.[0];
    const govtIdDocument = req.files?.govtIdDocument?.[0];
    if (avatar) update.avatarUrl = `/uploads/karagars/${avatar.filename}`;
    if (govtIdDocument) update.govtIdDocumentUrl = `/uploads/karagars/${govtIdDocument.filename}`;

    const k = await Karagar.findOneAndUpdate(
      { _id: req.params.id, isDeleted: { $ne: true } },
      update,
      { new: true, runValidators: true },
    );
    if (!k) {
      removeUploadedFiles(req.files);
      return res.status(404).json({ message: 'Karagar not found' });
    }
    res.json({ data: k });
  } catch (err) {
    removeUploadedFiles(req.files);
    res.status(400).json({ message: err.message });
  }
  },
);

// DELETE /karagars/:id — hide the Karagar while preserving historical references.
router.delete('/:id', auth, requireRole('admin', 'manager'), async (req, res) => {
  try {
    const k = await Karagar.findOneAndUpdate(
      { _id: req.params.id, isDeleted: { $ne: true } },
      { isActive: false, isDeleted: true },
      { new: true },
    );
    if (!k) return res.status(404).json({ message: 'Karagar not found' });
    res.json({ data: k, message: 'Karagar deleted' });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

module.exports = router;
